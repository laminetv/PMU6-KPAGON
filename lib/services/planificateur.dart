import 'dart:async';
import 'package:flutter/foundation.dart';
import 'calendrier_lectures.dart';
import 'lecteur_site.dart';
import 'suivi_sites.dart';

enum EtatEtape { attente, enCours, terminee, echec }

// Lectures :
// 1. à chaque période (H4, H3, H2, H1, puis toutes les 10 minutes à partir
//    de 45 minutes avant le départ), la LONACI puis les sites ;
// 2. après l'arrivée de la course 1, la course 2 prend le relais tout de suite ;
// 3. après l'arrivée, la LONACI toutes les 30 secondes ;
// 4. relance des sites seuls, à la demande.
// Chaque période (H4, H3, H2, H1, DM) se calcule indépendamment, à partir
// des sites disponibles à son moment. Un numéro non-partant ou disqualifié
// est exclu de toute ligne écrite après l'annonce. Une ligne écrite ne change plus.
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
  String _refSynthese = '';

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
  bool _arrete = false;
  String _jour = '';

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
    _cycle();
  }

  Future<void> forcer() => _cycle();

  Future<void> relancerSites() => _cycle(avecLonaci: false);

  // Appelé à chaque site lu : la dernière minute (DM) se met à jour pendant le passage
  void _surSiteLu() {
    if (_arrete) return;
    _majDMVigueur();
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
  }

  // Lit les sites pour la course en vigueur ; les lignes H sont écrites à la fin du passage
  Future<void> _lireSitesVigueur() async {
    final InfosJour? i = infos;
    if (i == null || (i.course1 == null && i.course2 == null)) return;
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
    _majSynthese(DateTime.now());
    _prevenir();
  }

  Future<bool> _lireLonaci() async {
    final String jour = dateDuJour();
    if (jour != _jour) {
      _jour = jour;
      infos = null;
      _lignes.clear();
      _figees.clear();
      _refSynthese = '';
    }
    try {
      final InfosJour nouveau = await lecteur.lire();
      final InfosJour? ancien = infos;
      infos = ancien == null ? nouveau : ancien.fusionner(nouveau);
      // Une nouvelle annonce de non-partant prend effet tout de suite sur la dernière minute
      _majDMVigueur();
      return true;
    } catch (_) {
      return false;
    }
  }

  static const Map<String, Duration> _periodes = {
    'H4': Duration(hours: 4, minutes: 10),
    'H3': Duration(hours: 3, minutes: 10),
    'H2': Duration(hours: 2, minutes: 10),
    'H1': Duration(hours: 1, minutes: 10),
  };

  // Vide les lignes si la course en vigueur a changé
  void _verifierCourse(InfoCourse c) {
    if (_refSynthese != c.reference) {
      _lignes.clear();
      _figees.clear();
      _refSynthese = c.reference;
    }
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

  // Met à jour la dernière minute (DM) pour la course en vigueur
  void _majDMVigueur() {
    final InfosJour? i = infos;
    if (i == null) return;
    final int n = numeroCourseVigueur(i);
    final InfoCourse? c = n == 1 ? i.course1 : i.course2;
    if (c == null || c.terminee) return;
    _verifierCourse(c);
    _majDM(DateTime.now(), n, c);
  }

  // DM : bases 3, 2, 1 recalculées dès 45 minutes avant le départ, à partir des sites disponibles
  void _majDM(DateTime maintenant, int n, InfoCourse c) {
    final DateTime? d = CalendrierLectures.depart(c, maintenant);
    if (d == null) return;
    if (suivi.complets(n) < 2) return;
    if (maintenant.isBefore(d.subtract(const Duration(minutes: 45)))) return;
    _lignes['DM'] = _bases(_classement(n));
  }

  // Synthèse écrite à la fin d'un passage. Chaque période est calculée à son moment,
  // à partir des sites disponibles : H4, H3, H2, H1 ne dépendent pas des autres.
  // Une ligne remplie est figée et ne change plus.
  void _majSynthese(DateTime maintenant) {
    final InfosJour? i = infos;
    if (i == null) return;
    final int n = numeroCourseVigueur(i);
    final InfoCourse? c = n == 1 ? i.course1 : i.course2;
    if (c == null || c.terminee) return;
    _verifierCourse(c);

    final DateTime? d = CalendrierLectures.depart(c, maintenant);
    if (d == null) return;

    final int complets = suivi.complets(n);
    if (complets < 2) {
      _etape(3, EtatEtape.echec,
          'Synthèse impossible : moins de 2 sites complets');
      return;
    }

    final List<int> cl = _classement(n);
    for (final MapEntry<String, Duration> p in _periodes.entries) {
      if (_figees.contains(p.key)) continue;
      if (maintenant.isBefore(d.subtract(p.value))) continue;
      _lignes[p.key] = p.key == 'H1' ? _bases(cl) : _sixChevaux(cl);
      _figees.add(p.key);
    }

    _majDM(maintenant, n, c);

    _etape(3, EtatEtape.terminee,
        'Synthèse sur $complets sites · ${c.reference}');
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
    super.dispose();
  }
}
