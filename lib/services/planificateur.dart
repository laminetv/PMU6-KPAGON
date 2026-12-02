import 'dart:async';
import 'package:flutter/foundation.dart';
import 'calendrier_lectures.dart';
import 'lecteur_site.dart';
import 'service_premier_plan.dart';
import 'suivi_sites.dart';

enum EtatEtape { attente, enCours, terminee, echec }

// Lectures :
// 1. chaque période (H4, H3, H2, H1) : un passage des sites démarre 10 minutes
//    avant son heure (ou tout de suite si l'heure est déjà passée) ;
// 2. à la fin d'un passage complet (3 tours), les périodes dont l'heure est passée
//    sont écrites une seule fois, puis figées ;
// 3. démarrage tardif : une période déjà passée à l'ouverture s'écrit dès qu'un
//    site est complet, avec la synthèse provisoire ;
// 4. DM (dernière minute) : recalculée à la fin de chaque passage complet et à
//    chaque lecture programmée (toutes les 10 minutes), jusqu'au départ ;
// 5. après l'arrivée de la course 1, la course 2 prend le relais ;
// 6. après l'arrivée, la LONACI toutes les 30 secondes.
// Le service de premier plan garde l'application active en arrière-plan.
class Planificateur extends ChangeNotifier {
  Planificateur(this.lecteur, this.suivi) {
    suivi.surLecture = _surSiteLu;
  }

  final LecteurSite lecteur;
  final SuiviSites suivi;

  InfosJour? infos;
  bool enCours = false;
  bool lectureLonaci = false;
  String message = '';

  final Map<String, List<List<int>>> _lignes = {};
  final Set<String> _figees = {};
  // Périodes dont le passage des sites a déjà été lancé pour cette course
  final Set<String> _passages = {};
  // Périodes déjà passées au moment de leur premier passage (démarrage tardif)
  final Set<String> _tardives = {};
  String _refSynthese = '';

  // Vrai pendant qu'un passage recalcule la dernière minute (DM).
  // L'écran s'en sert pour colorer le mot « DERNIÈRE MINUTE ».
  bool dmEnMiseAJour = false;

  // 1 LONACI, 2 Sites, 3 Synthèse, 4 Dernière minute
  final Map<int, EtatEtape> _etapes = {
    1: EtatEtape.attente,
    2: EtatEtape.attente,
    3: EtatEtape.attente,
    4: EtatEtape.attente,
  };
  final Map<int, String> _detail = {
    1: 'Pas encore lue',
    2: 'Pas encore lus',
    3: 'Pas encore faite',
    4: 'Aucune information pour le moment',
  };

  Timer? _minuteurLectures;
  Timer? _minuteurResultat;
  Timer? _minuteurDepart;
  Timer? _minuteurPeriode;
  bool _arrete = false;
  String _jour = '';

  // Heure de chaque période avant le départ
  static const Map<String, Duration> _periodes = {
    'H4': Duration(hours: 4),
    'H3': Duration(hours: 3),
    'H2': Duration(hours: 2),
    'H1': Duration(hours: 1),
  };

  List<List<int>> ligne(String cle) => _lignes[cle] ?? const [];

  EtatEtape etape(int n) => _etapes[n] ?? EtatEtape.attente;

  int get numeroVigueur {
    final InfosJour? i = infos;
    return i == null ? 1 : numeroCourseVigueur(i);
  }

  String resumeEtapes() {
    const Map<int, String> noms = {
      1: 'LONACI',
      2: 'Sites',
      3: 'Synthèse',
      4: 'Dernière minute',
    };
    return noms.entries
        .map((e) => '${e.key} ${e.value} : ${_detail[e.key] ?? ''}')
        .join('\n');
  }

  void _etape(int n, EtatEtape e, String texte) {
    _etapes[n] = e;
    _detail[n] = texte;
  }

  bool get actualise => lectureLonaci || attendResultat;

  bool get attendResultat {
    final InfosJour? i = infos;
    if (i == null) return false;
    final DateTime maintenant = DateTime.now();
    for (final InfoCourse? c in [i.course1, i.course2]) {
      if (c == null || c.terminee) continue;
      final DateTime? d = CalendrierLectures.depart(c, maintenant);
      if (d == null) continue;
      if (maintenant.isBefore(d)) continue;
      if (maintenant.difference(d) > const Duration(hours: 6)) continue;
      return true;
    }
    return false;
  }

  void demarrer() {
    ServicePremierPlan.demarrer();
    _cycle();
  }

  Future<void> forcer() => _cycle();

  Future<void> relancerSites() => _cycle(avecLonaci: false);

  // Appelé à chaque site lu : une période de démarrage tardif s'écrit dès qu'un site est complet
  void _surSiteLu() {
    if (_arrete) return;
    _ecrireTardives();
    _prevenir();
  }

  Future<void> _cycle({bool avecLonaci = true}) async {
    if (enCours) return;
    enCours = true;
    message = avecLonaci ? 'Lecture en cours…' : 'Lecture des sites…';
    _prevenir();

    bool lonaciOk = true;
    if (avecLonaci) {
      lectureLonaci = true;
      _etape(1, EtatEtape.enCours, 'Lecture en cours…');
      _prevenir();
      lonaciOk = await _lireLonaci();
      lectureLonaci = false;
      final InfosJour? lu = infos;
      final bool trouvees =
          lu != null && (lu.course1 != null || lu.course2 != null);
      if (lonaciOk && trouvees) {
        _etape(1, EtatEtape.terminee, 'Courses trouvées');
      } else {
        _etape(1, EtatEtape.echec,
            lonaciOk ? 'Aucune course trouvée' : 'LONACI non lue');
      }
    }

    await _lireSitesVigueur();

    if (avecLonaci) {
      final DateTime suivante = _suivante(lonaciOk);
      _programmer(suivante);
      final String quand =
          '${suivante.hour}h${suivante.minute.toString().padLeft(2, '0')}';
      if (!lonaciOk) {
        message = 'Site non lu, nouvel essai à $quand';
      } else if (infos?.complet == true) {
        message = 'Courses trouvées, prochaine lecture à $quand';
      } else {
        message = 'Courses incomplètes, nouvel essai à $quand';
      }
    } else {
      message =
          'Sites relus : ${suivi.complets(numeroVigueur)} sur ${suivi.total} complets';
    }

    enCours = false;
    _prevenir();
    _programmerDepart();
    _surveillerResultat();
    _programmerPeriodes();
  }

  // Passage complet des sites pour la course en vigueur (3 tours), puis fin de passage
  Future<void> _lireSitesVigueur() async {
    final InfosJour? i = infos;
    if (i == null || (i.course1 == null && i.course2 == null)) return;
    _marquerTardives(i);
    _etape(2, EtatEtape.enCours, 'Lecture des sites…');
    _prevenir();
    await suivi.lancer(i);
    if (_arrete) return;
    final int n = numeroCourseVigueur(i);
    final int complets = suivi.complets(n);
    _etape(
      2,
      complets > 0 ? EtatEtape.terminee : EtatEtape.echec,
      'Sites complets : $complets sur ${suivi.total}',
    );
    _finPassage();
    _prevenir();
  }

  Future<bool> _lireLonaci() async {
    final String jour = dateDuJour();
    if (jour != _jour) {
      _jour = jour;
      infos = null;
      _lignes.clear();
      _figees.clear();
      _passages.clear();
      _tardives.clear();
      _refSynthese = '';
    }
    try {
      final InfosJour nouveau = await lecteur.lire();
      final InfosJour? ancien = infos;
      infos = ancien == null ? nouveau : ancien.fusionner(nouveau);
      return true;
    } catch (_) {
      return false;
    }
  }

  // Vide les lignes, les passages et les périodes tardives si la course en vigueur a changé
  void _verifierCourse(InfoCourse c) {
    if (_refSynthese != c.reference) {
      _lignes.clear();
      _figees.clear();
      _passages.clear();
      _tardives.clear();
      _refSynthese = c.reference;
    }
  }

  // Marque comme tardives les périodes déjà passées avant leur premier passage
  void _marquerTardives(InfosJour i) {
    final int n = numeroCourseVigueur(i);
    final InfoCourse? c = n == 1 ? i.course1 : i.course2;
    if (c == null || c.terminee) return;
    _verifierCourse(c);
    final DateTime maintenant = DateTime.now();
    final DateTime? d = CalendrierLectures.depart(c, maintenant);
    if (d == null) return;
    for (final MapEntry<String, Duration> p in _periodes.entries) {
      if (_figees.contains(p.key) || _passages.contains(p.key)) continue;
      if (!maintenant.isBefore(d.subtract(p.value))) {
        _tardives.add(p.key);
      }
    }
  }

  // Écrit les périodes tardives dès qu'il y a au moins un site complet
  void _ecrireTardives() {
    final InfosJour? i = infos;
    if (i == null) return;
    final int n = numeroCourseVigueur(i);
    final InfoCourse? c = n == 1 ? i.course1 : i.course2;
    if (c == null || c.terminee) return;
    _verifierCourse(c);
    final DateTime maintenant = DateTime.now();
    final DateTime? d = CalendrierLectures.depart(c, maintenant);
    if (d == null) return;
    if (suivi.complets(n) < 1) return;
    for (final MapEntry<String, Duration> p in _periodes.entries) {
      if (_figees.contains(p.key) || !_tardives.contains(p.key)) continue;
      if (maintenant.isBefore(d.subtract(p.value))) continue;
      _ecrire(p.key, n, c);
    }
  }

  // Programme la prochaine action : un passage (avant une période, ou à nouveau
  // si une période est passée sans résultat) ou la fin de passage à l'heure de la période
  void _programmerPeriodes() {
    _minuteurPeriode?.cancel();
    final InfosJour? i = infos;
    if (i == null || _arrete) return;
    final int n = numeroCourseVigueur(i);
    final InfoCourse? c = n == 1 ? i.course1 : i.course2;
    if (c == null || c.terminee) return;
    final DateTime maintenant = DateTime.now();
    final DateTime? d = CalendrierLectures.depart(c, maintenant);
    if (d == null) return;

    DateTime? quand;
    bool passageAFaire = false;
    for (final MapEntry<String, Duration> p in _periodes.entries) {
      if (_figees.contains(p.key)) continue;
      final DateTime periode = d.subtract(p.value);
      final DateTime lancement =
          periode.subtract(const Duration(minutes: 10));
      final DateTime evenement;
      final bool passage;
      if (!_passages.contains(p.key)) {
        evenement = lancement.isAfter(maintenant) ? lancement : maintenant;
        passage = true;
      } else if (periode.isAfter(maintenant)) {
        evenement = periode;
        passage = false;
      } else {
        // Période passée sans résultat : nouveau passage dans 2 minutes
        evenement = maintenant.add(const Duration(minutes: 2));
        passage = true;
      }
      if (quand == null || evenement.isBefore(quand)) {
        quand = evenement;
        passageAFaire = passage;
      }
    }
    if (quand == null) return;

    _minuteurPeriode = Timer(quand.difference(maintenant), () async {
      if (_arrete) return;
      if (passageAFaire) {
        final bool lance = await _passage();
        if (!lance) {
          _minuteurPeriode =
              Timer(const Duration(minutes: 1), _programmerPeriodes);
          return;
        }
      } else {
        _finPassage();
      }
      _prevenir();
      _programmerPeriodes();
    });
  }

  // Lance un passage des sites. Renvoie false si un passage est déjà en cours.
  Future<bool> _passage() async {
    if (enCours) return false;
    enCours = true;
    _prevenir();
    await _lireSitesVigueur();
    enCours = false;
    _prevenir();
    return true;
  }

  // Fin de passage complet : marque les périodes dont le passage est dû,
  // écrit celles dont l'heure est passée, puis met à jour la dernière minute
  void _finPassage() {
    final InfosJour? i = infos;
    if (i == null) return;
    final int n = numeroCourseVigueur(i);
    final InfoCourse? c = n == 1 ? i.course1 : i.course2;
    if (c == null || c.terminee) return;
    _verifierCourse(c);

    final DateTime maintenant = DateTime.now();
    final DateTime? d = CalendrierLectures.depart(c, maintenant);
    if (d == null) return;

    for (final MapEntry<String, Duration> p in _periodes.entries) {
      if (_figees.contains(p.key)) continue;
      final DateTime lancement =
          d.subtract(p.value).subtract(const Duration(minutes: 10));
      if (!lancement.isAfter(maintenant)) _passages.add(p.key);
    }

    for (final MapEntry<String, Duration> p in _periodes.entries) {
      if (_figees.contains(p.key)) continue;
      if (!_passages.contains(p.key)) continue;
      if (maintenant.isBefore(d.subtract(p.value))) continue;
      if (suivi.complets(n) < 1) {
        _etape(3, EtatEtape.echec, 'Synthèse impossible : aucun site complet');
        break;
      }
      _ecrire(p.key, n, c);
    }

    _majDMVigueur();
  }

  // Écrit une ligne de période une seule fois, puis la fige
  void _ecrire(String cle, int n, InfoCourse c) {
    final List<int> cl = _classement(n);
    if (cl.isEmpty) return;
    _lignes[cle] = cle == 'H1' ? _bases(cl) : _sixChevaux(cl);
    _figees.add(cle);
    _etape(3, EtatEtape.terminee,
        'Synthèse sur ${suivi.complets(n)} sites · ${c.reference}');
  }

  // Numéros exclus pour la course n : non-partants et disqualifiés annoncés
  Set<int> _exclus(int n) {
    final InfosJour? i = infos;
    if (i == null) return {};
    final InfoCourse? c = n == 1 ? i.course1 : i.course2;
    return c == null ? {} : c.nonPartants.toSet();
  }

  // Classement des numéros par nombre de sites qui les citent, sans les exclus
  List<int> _classement(int n) {
    final Map<int, int> comptes = suivi.comptes(n);
    final Set<int> exclus = _exclus(n);
    return comptes.keys.where((k) => !exclus.contains(k)).toList()
      ..sort((a, b) {
        final int parCompte = comptes[b]!.compareTo(comptes[a]!);
        return parCompte != 0 ? parCompte : a.compareTo(b);
      });
  }

  List<List<int>> _bases(List<int> cl) => [
        cl.take(1).toList(),
        cl.take(2).toList(),
        cl.take(3).toList(),
      ];

  List<List<int>> _sixChevaux(List<int> cl) => [
        cl.take(3).toList(),
        cl.skip(3).take(3).toList(),
      ];

  // DM : bases 3, 2, 1 dès 45 minutes avant le départ.
  // Appelée en fin de passage et par les lectures programmées.
  // Marque aussi « DM en mise à jour » pendant le recalcul.
  void _majDMVigueur() {
    final InfosJour? i = infos;
    if (i == null) return;
    final int n = numeroCourseVigueur(i);
    final InfoCourse? c = n == 1 ? i.course1 : i.course2;
    if (c == null || c.terminee) return;
    _verifierCourse(c);
    final DateTime maintenant = DateTime.now();
    final DateTime? d = CalendrierLectures.depart(c, maintenant);
    if (d == null) return;
    if (suivi.complets(n) < 1) return;
    if (maintenant.isBefore(d.subtract(const Duration(minutes: 45)))) return;
    dmEnMiseAJour = true;
    _lignes['DM'] = _bases(_classement(n));
    dmEnMiseAJour = false;
  }

  DateTime _suivante(bool lonaciOk) {
    final DateTime maintenant = DateTime.now();
    final InfosJour? i = infos;
    if (!lonaciOk ||
        i == null ||
        (i.course1 == null && i.course2 == null) ||
        !i.complet) {
      return maintenant.add(const Duration(minutes: 10));
    }
    final DateTime? prochaine = CalendrierLectures.prochaine(i, maintenant);
    if (prochaine != null) return prochaine;
    return DateTime(maintenant.year, maintenant.month, maintenant.day + 1, 6);
  }

  void _programmer(DateTime quand) {
    _minuteurLectures?.cancel();
    Duration attente = quand.difference(DateTime.now());
    if (attente.isNegative) attente = const Duration(minutes: 1);
    _minuteurLectures = Timer(attente, _surLectureProgrammee);
  }

  void _surLectureProgrammee() {
    if (enCours) {
      _programmer(DateTime.now().add(const Duration(minutes: 1)));
      return;
    }
    _cycle();
  }

  void _surveillerResultat() {
    _minuteurResultat?.cancel();
    if (_arrete || !attendResultat) return;
    _minuteurResultat = Timer(const Duration(seconds: 30), _lireResultat);
  }

  Future<void> _lireResultat() async {
    if (_arrete) return;
    if (enCours) {
      _surveillerResultat();
      return;
    }
    enCours = true;
    lectureLonaci = true;
    _prevenir();

    final bool c1AvantTerminee = infos?.course1?.terminee ?? false;
    await _lireLonaci();
    lectureLonaci = false;
    final bool c1Terminee = infos?.course1?.terminee ?? false;

    if (!c1AvantTerminee && c1Terminee) {
      await _lireSitesVigueur();
    }

    enCours = false;
    _prevenir();
    _programmerDepart();
    _surveillerResultat();
    _programmerPeriodes();
  }

  void _programmerDepart() {
    _minuteurDepart?.cancel();
    final InfosJour? i = infos;
    if (i == null || _arrete) return;
    final DateTime maintenant = DateTime.now();
    DateTime? prochain;
    for (final InfoCourse? c in [i.course1, i.course2]) {
      if (c == null || c.terminee) continue;
      final DateTime? d = CalendrierLectures.depart(c, maintenant);
      if (d == null || !d.isAfter(maintenant)) continue;
      if (prochain == null || d.isBefore(prochain)) prochain = d;
    }
    if (prochain == null) return;
    _minuteurDepart = Timer(prochain.difference(maintenant), () {
      _prevenir();
      _surveillerResultat();
      _programmerDepart();
    });
  }

  void _prevenir() {
    if (!_arrete) notifyListeners();
  }

  @override
  void dispose() {
    _arrete = true;
    _minuteurLectures?.cancel();
    _minuteurResultat?.cancel();
    _minuteurDepart?.cancel();
    _minuteurPeriode?.cancel();
    super.dispose();
  }
}
