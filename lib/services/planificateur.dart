import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'calendrier_lectures.dart';
import 'lecteur_site.dart';
import 'service_premier_plan.dart';
import 'suivi_sites.dart';

enum EtatEtape { attente, enCours, terminee, echec }

// Couleur de la dernière minute : repos (gris), travail (vert), changement (bleu)
enum EtatDM { repos, travail, changement }

// Règles :
// 1. chaque période (H4, H3, H2, H1) : un passage des sites démarre
//    16 minutes avant son heure (ou tout de suite si l'heure est passée) ;
// 2. à l'heure de la période, elle est écrite avec les sites qui ont répondu
//    à ce moment, puis figée. H4, H3 et H2 reçoivent les 6 numéros de la
//    synthèse, sans bases. H1 reçoit 3 bases distinctes (1, 2 et 3 numéros) ;
// 3. dernière minute (DM) : une proposition à 45, 30 et 15 minutes du départ.
//    Ce sont des bases (1, 2 et 3 numéros), prises parmi les sites qui ont
//    répondu à l'heure du moment. Un numéro non-partant ou disqualifié
//    n'entre plus dans ces bases ;
// 4. après l'arrivée de la course 1, la course 2 prend le relais ;
// 5. sites qui publient tard : relus en boucle courte (toutes les 2 minutes)
//    entre 20 et 5 minutes avant le départ, sans relancer tous les sites.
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
  // Moments de dernière minute déjà traités pour la course en vigueur
  final Set<int> _dmTraitees = {};
  String _refSynthese = '';

  bool _dmTravail = false;
  // Vrai pendant qu'un passage de sites tourne (sert à la rotation du bouton)
  bool _sitesEnCours = false;
  DateTime? _dmChangementJusquA;
  Timer? _minuteurChangementDM;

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
  Timer? _minuteurDM;
  Timer? _minuteurTardif;
  bool _arrete = false;
  String _jour = '';
  bool _charge = false;
  bool _premierCycle = true;

  static const String _cleStockage = 'planificateur_v1';

  // Heure de chaque période avant le départ
  static const Map<String, Duration> _periodes = {
    'H4': Duration(hours: 4),
    'H3': Duration(hours: 3),
    'H2': Duration(hours: 2),
    'H1': Duration(hours: 1),
  };

  // Moments de la dernière minute, en minutes avant le départ
  static const List<int> _minutesDM = [45, 30, 15];

  // Sites qui publient tard : nom exact tel qu'il figure dans la liste des sites
  static const Set<String> _sitesTardifs = {'Equidia'};
  // Fenêtre de la boucle courte : de 20 minutes à 5 minutes avant le départ
  static const int _tardifDebutMin = 20;
  static const int _tardifFinMin = 5;
  static const Duration _tardifIntervalle = Duration(minutes: 2);

  List<List<int>> ligne(String cle) => _lignes[cle] ?? const [];

  EtatEtape etape(int n) => _etapes[n] ?? EtatEtape.attente;

  // Couleur du libellé de la dernière minute
  EtatDM get etatDM {
    if (_dmTravail) return EtatDM.travail;
    final DateTime? fin = _dmChangementJusquA;
    if (fin != null && DateTime.now().isBefore(fin)) {
      return EtatDM.changement;
    }
    return EtatDM.repos;
  }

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

  // Rotation du bouton : LONACI en cours, ou passage des sites en cours.
  // L'attente d'un résultat ne fait plus tourner le bouton.
  bool get actualise => lectureLonaci || _sitesEnCours;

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

  Future<void> demarrer() async {
    await _charger();
    ServicePremierPlan.demarrer();
    _cycle();
  }

  Future<void> forcer() => _cycle();

  Future<void> relancerSites() => _cycle(avecLonaci: false);

  // Appelé à chaque site lu : la zone 5 se met à jour
  void _surSiteLu() {
    if (_arrete) return;
    _prevenir();
  }

  // Recharge les lignes déjà écrites pour le jour en cours (après un arrêt de l'application)
  Future<void> _charger() async {
    if (_charge) return;
    _charge = true;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? brut = prefs.getString(_cleStockage);
      if (brut == null) return;
      final Map<String, dynamic> m = jsonDecode(brut) as Map<String, dynamic>;
      if (m['jour'] != dateDuJour()) return;
      _refSynthese = m['ref'] as String? ?? '';
      _lignes
        ..clear()
        ..addAll((m['lignes'] as Map<String, dynamic>).map((k, v) => MapEntry(
            k,
            (v as List)
                .map((g) => List<int>.from(g as List))
                .toList())));
      _figees
        ..clear()
        ..addAll(List<String>.from(m['figees'] as List));
      _dmTraitees
        ..clear()
        ..addAll(List<int>.from(m['dmTraitees'] as List));
      _jour = dateDuJour();
    } catch (_) {
      // Données illisibles : on repart de zéro
    }
  }

  // Sauvegarde les lignes écrites, pour les retrouver après un arrêt
  Future<void> _sauver() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cleStockage,
        jsonEncode({
          'jour': dateDuJour(),
          'ref': _refSynthese,
          'lignes': _lignes,
          'figees': _figees.toList(),
          'dmTraitees': _dmTraitees.toList(),
        }),
      );
    } catch (_) {
      // Sauvegarde impossible : les lignes restent en mémoire pour cette session
    }
  }

  // Au premier cycle après un démarrage, les périodes déjà passées sans donnée
  // sauvegardée sont marquées faites (vides) : elles ne reçoivent pas le classement du moment
  void _marquerPeriodesPassees() {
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
      if (!maintenant.isBefore(d.subtract(p.value))) {
        _figees.add(p.key);
      }
    }
    _sauver();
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

    if (_premierCycle) {
      _premierCycle = false;
      _marquerPeriodesPassees();
    }

    await _passageSites();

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
    _programmerDM();
    _programmerTardifs();
    _sauver();
  }

  // Un passage complet des sites (3 tours), puis écriture des périodes dues
  Future<void> _passageSites() async {
    final InfosJour? i = infos;
    if (i == null || (i.course1 == null && i.course2 == null)) return;
    _sitesEnCours = true;
    _etape(2, EtatEtape.enCours, 'Lecture des sites…');
    _prevenir();
    try {
      await suivi.lancer(i);
    } finally {
      // Le bouton arrête de tourner dès que les sites ont fini
      _sitesEnCours = false;
    }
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
    _sauver();
  }

  Future<bool> _lireLonaci() async {
    final String jour = dateDuJour();
    if (jour != _jour) {
      _jour = jour;
      infos = null;
      _reinitialiser();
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

  // Vide tout si la course en vigueur a changé
  void _verifierCourse(InfoCourse c) {
    if (_refSynthese != c.reference) {
      _reinitialiser();
      _refSynthese = c.reference;
    }
  }

  void _reinitialiser() {
    _lignes.clear();
    _figees.clear();
    _dmTraitees.clear();
    _dmChangementJusquA = null;
    _sauver();
  }

  // Programme le prochain événement : lancement d'un passage (16 min avant une période)
  // ou écriture d'une période à son heure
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
    bool passage = false;
    for (final MapEntry<String, Duration> p in _periodes.entries) {
      if (_figees.contains(p.key)) continue;
      final DateTime periode = d.subtract(p.value);
      final DateTime lancement =
          periode.subtract(const Duration(minutes: 16));
      final DateTime evenement;
      final bool estPassage;
      if (lancement.isAfter(maintenant)) {
        evenement = lancement;
        estPassage = true;
      } else if (periode.isAfter(maintenant)) {
        evenement = periode;
        estPassage = false;
      } else {
        // Période passée non figée : un passage tout de suite
        evenement = maintenant;
        estPassage = true;
      }
      if (quand == null || evenement.isBefore(quand)) {
        quand = evenement;
        passage = estPassage;
      }
    }
    if (quand == null) return;

    _minuteurPeriode = Timer(quand.difference(maintenant), () {
      if (_arrete) return;
      if (passage) {
        if (enCours) {
          _minuteurPeriode =
              Timer(const Duration(minutes: 1), _programmerPeriodes);
          return;
        }
        enCours = true;
        _prevenir();
        // Le passage tourne en arrière-plan : la période sera écrite à son heure,
        // avec les sites qui ont répondu à ce moment
        _passageSites().whenComplete(() {
          enCours = false;
          _prevenir();
        });
      } else {
        _finPassage();
      }
      _prevenir();
      _programmerPeriodes();
    });
  }

  // Fin de passage : écrit les périodes dont l'heure est passée et non figée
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
      if (maintenant.isBefore(d.subtract(p.value))) continue;
      if (suivi.complets(n) < 1) {
        _etape(3, EtatEtape.echec, 'Synthèse impossible : aucun site complet');
        break;
      }
      _ecrire(p.key, n, c);
    }
    _sauver();
  }

  // Écrit une période une seule fois, puis la fige.
  // H4, H3 et H2 reçoivent 6 numéros en deux groupes de 3 ; H1 reçoit 3 bases distinctes.
  void _ecrire(String cle, int n, InfoCourse c) {
    final List<int> cl = _classement(n);
    if (cl.isEmpty) return;
    _lignes[cle] = cle == 'H1' ? _basesH1(cl) : _sixChevaux(cl);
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

  // Classement des numéros par nombre de sites, puis par rang, sans les exclus
  List<int> _classement(int n) {
    final Set<int> exclus = _exclus(n);
    return suivi.classement(n).where((k) => !exclus.contains(k)).toList();
  }

  // Bases de la dernière minute : 1, 2 et 3 numéros (un même numéro peut revenir d'une base à l'autre)
  List<List<int>> _bases(List<int> cl) => [
        cl.take(1).toList(),
        cl.take(2).toList(),
        cl.take(3).toList(),
      ];

  // Ligne de 6 numéros en deux groupes (3 + 3), pour H4, H3 et H2
  List<List<int>> _sixChevaux(List<int> cl) => [
        cl.take(3).toList(),
        cl.skip(3).take(3).toList(),
      ];

  // Ligne H1 : base de 1, base de 2 et base de 3, sans numéro répété dans la ligne
  List<List<int>> _basesH1(List<int> cl) => [
        cl.take(1).toList(),
        cl.skip(1).take(2).toList(),
        cl.skip(3).take(3).toList(),
      ];

  // Dernière minute : programme le prochain moment (45, 30 ou 15 minutes avant le départ).
  // Le passage commence 10 minutes avant ; le moment lui-même est écrit à son heure exacte.
  // Un moment déjà passé à l'ouverture est ignoré.
  void _programmerDM() {
    _minuteurDM?.cancel();
    final InfosJour? i = infos;
    if (i == null || _arrete) return;
    final int n = numeroCourseVigueur(i);
    final InfoCourse? c = n == 1 ? i.course1 : i.course2;
    if (c == null || c.terminee) return;
    _verifierCourse(c);

    final DateTime maintenant = DateTime.now();
    final DateTime? d = CalendrierLectures.depart(c, maintenant);
    if (d == null) return;

    // Moments encore à venir, du plus proche au plus lointain dans le temps
    final List<int> aVenir = _minutesDM
        .where((m) => !_dmTraitees.contains(m))
        .where((m) => d.subtract(Duration(minutes: m)).isAfter(maintenant))
        .toList()
      ..sort((a, b) => b.compareTo(a));
    // Les moments passés sans être traités sont marqués faits : pas de rattrapage
    for (final int m in _minutesDM) {
      if (!_dmTraitees.contains(m) &&
          !d.subtract(Duration(minutes: m)).isAfter(maintenant)) {
        _dmTraitees.add(m);
      }
    }
    if (aVenir.isEmpty) return;

    final int m = aVenir.first;
    final DateTime moment = d.subtract(Duration(minutes: m));
    final DateTime lancement = moment.subtract(const Duration(minutes: 10));
    final DateTime debut =
        lancement.isAfter(maintenant) ? lancement : maintenant;

    _minuteurDM = Timer(debut.difference(maintenant), () {
      _passageDM(m);
    });
  }

  // Lancement des sites, puis écriture de la dernière minute à l'heure du moment,
  // avec les sites qui ont répondu à ce moment (sans attendre la fin des tours)
  Future<void> _passageDM(int m) async {
    if (_arrete) return;
    if (enCours) {
      _minuteurDM = Timer(const Duration(minutes: 1), () => _passageDM(m));
      return;
    }
    final InfosJour? i = infos;
    if (i == null) return;
    final int n = numeroCourseVigueur(i);
    final InfoCourse? c = n == 1 ? i.course1 : i.course2;
    if (c == null || c.terminee) return;

    enCours = true;
    _dmTravail = true;
    _prevenir();

    // Les sites tournent en arrière-plan, sans bloquer la dernière minute
    _passageSites();

    // Attend l'heure exacte du moment avant d'écrire la proposition
    final DateTime? d = CalendrierLectures.depart(c, DateTime.now());
    if (d != null) {
      final DateTime moment = d.subtract(Duration(minutes: m));
      final Duration attente = moment.difference(DateTime.now());
      if (!attente.isNegative) {
        await Future<void>.delayed(attente);
      }
    }

    if (!_arrete) {
      _dmTraitees.add(m);
      _majDM(n);
    }

    _dmTravail = false;
    enCours = false;
    _prevenir();
    _programmerDM();
    _programmerTardifs();
    _sauver();
  }

  // Écrit la ligne DM (bases 1, 2 et 3) ; signale un changement pendant 10 secondes
  void _majDM(int n) {
    if (suivi.complets(n) < 1) return;
    final List<List<int>> nouvelle = _bases(_classement(n));
    final bool change = !_identique(_lignes['DM'], nouvelle);
    _lignes['DM'] = nouvelle;
    if (change) {
      _dmChangementJusquA = DateTime.now().add(const Duration(seconds: 10));
      _minuteurChangementDM?.cancel();
      _minuteurChangementDM = Timer(const Duration(seconds: 10), _prevenir);
    }
  }

  bool _identique(List<List<int>>? a, List<List<int>> b) {
    if (a == null || a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i].length != b[i].length) return false;
      for (int j = 0; j < a[i].length; j++) {
        if (a[i][j] != b[i][j]) return false;
      }
    }
    return true;
  }

  // Boucle courte pour les sites qui publient tard : démarre 20 minutes avant le départ,
  // relit toutes les 2 minutes, et s'arrête 5 minutes avant le départ
  void _programmerTardifs() {
    if (_arrete) return;
    if (_minuteurTardif?.isActive ?? false) return;
    final InfosJour? i = infos;
    if (i == null) return;
    final int n = numeroCourseVigueur(i);
    final InfoCourse? c = n == 1 ? i.course1 : i.course2;
    if (c == null || c.terminee) return;

    final DateTime maintenant = DateTime.now();
    final DateTime? d = CalendrierLectures.depart(c, maintenant);
    if (d == null) return;

    final DateTime debut = d.subtract(const Duration(minutes: _tardifDebutMin));
    final DateTime fin = d.subtract(const Duration(minutes: _tardifFinMin));
    if (!maintenant.isBefore(fin)) return;

    final Duration attente =
        debut.isAfter(maintenant) ? debut.difference(maintenant) : Duration.zero;

    _minuteurTardif = Timer(attente, () {
      if (_arrete) return;
      _relireTardifs(n);
      _minuteurTardif = Timer.periodic(_tardifIntervalle, (t) {
        if (_arrete || !DateTime.now().isBefore(fin)) {
          t.cancel();
          return;
        }
        _relireTardifs(n);
      });
    });
  }

  // Relit les sites tardifs, puis met à jour les périodes dues et la dernière minute
  Future<void> _relireTardifs(int n) async {
    if (_arrete || _sitesEnCours) return;
    final InfosJour? i = infos;
    if (i == null) return;

    _sitesEnCours = true;
    _prevenir();
    try {
      await suivi.relireSeuls(i, _sitesTardifs);
    } finally {
      _sitesEnCours = false;
    }
    if (_arrete) return;

    _finPassage();
    _majDM(n);
    _prevenir();
    _sauver();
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
      await _passageSites();
    }

    enCours = false;
    _prevenir();
    _programmerDepart();
    _surveillerResultat();
    _programmerPeriodes();
    _programmerDM();
    _programmerTardifs();
    _sauver();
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
    _minuteurDM?.cancel();
    _minuteurChangementDM?.cancel();
    _minuteurTardif?.cancel();
    super.dispose();
  }
}
