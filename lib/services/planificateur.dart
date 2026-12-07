import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'calendrier_lectures.dart';
import 'lecteur_site.dart';
import 'service_premier_plan.dart';
import 'suivi_sites.dart';

enum EtatEtape { attente, enCours, terminee, echec }

enum EtatDM { repos, travail, changement }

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
  final Set<int> _dmTraitees = {};
  String _refSynthese = '';
  List<int> _dernierClassement = const [];

  // Ligne « Outsider · Toca » : numéros cités par 2 sites ou plus, hors synthèse
  List<int> _toca = const [];

  bool _dmTravail = false;
  bool _sitesEnCours = false;
  DateTime? _dmChangementJusquA;
  Timer? _minuteurChangementDM;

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
  static const String _cleHistorique = 'historique_v1';
  static const int _joursHistorique = 60;

  // H4 retiré : le départ se fait à H3
  static const Map<String, Duration> _periodes = {
    'H3': Duration(hours: 3),
    'H2': Duration(hours: 2),
    'H1': Duration(hours: 1),
  };

  static const List<int> _minutesDM = [45, 30, 15];

  static const Set<String> _sitesTardifs = {'Equidia'};
  static const int _tardifDebutMin = 20;
  static const int _tardifFinMin = 5;
  static const Duration _tardifIntervalle = Duration(minutes: 2);

  static const int _avanceRecherche = 16;
  static const int _graceRecherche = 10;
  static const int _avanceDM = 10;
  static const int _graceDM = 5;

  List<List<int>> ligne(String cle) {
    if (cle == 'TOCA') return _toca.isEmpty ? const [] : [_toca];
    return _lignes[cle] ?? const [];
  }

  EtatEtape etape(int n) => _etapes[n] ?? EtatEtape.attente;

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

  Future<void> forcer() => _cycle(manuel: true);

  Future<void> relancerSites() => _cycle(avecLonaci: false, manuel: true);

  void _surSiteLu() {
    if (_arrete) return;
    _prevenir();
  }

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
      _dernierClassement =
          List<int>.from(m['dernierClassement'] as List? ?? const []);
      _toca = List<int>.from(m['toca'] as List? ?? const []);
      _jour = dateDuJour();
    } catch (_) {}
  }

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
          'dernierClassement': _dernierClassement,
          'toca': _toca,
        }),
      );
    } catch (_) {}
  }

  // Historique : enregistré dès que l'arrivée est affichée, avec les placements présents
  Future<void> _enregistrerHistorique(InfoCourse c) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<dynamic> liste = jsonDecode(
              prefs.getString(_cleHistorique) ?? '[]') as List<dynamic>;

      final String cle = '${dateDuJour()}|${c.reference}';
      final bool dejaLa = liste.any((e) => (e as Map)['cle'] == cle);
      if (!dejaLa) {
        liste.add({
          'cle': cle,
          'jour': dateDuJour(),
          'heure': c.heure,
          'reference': c.reference,
          'arrivee': c.arrivee,
          'lignes': {
            for (final String k in ['DM', 'H1', 'H2', 'H3'])
              k: _lignes[k] ?? const [],
            'TOCA': _toca.isEmpty ? const [] : [_toca],
          },
        });
      }

      final DateTime limite =
          DateTime.now().subtract(const Duration(days: _joursHistorique));
      liste.removeWhere((e) {
        final DateTime? d =
            DateTime.tryParse(((e as Map)['jour'] as String?) ?? '');
        return d == null || d.isBefore(limite);
      });

      await prefs.setString(_cleHistorique, jsonEncode(liste));
    } catch (_) {}
  }

  void _verifierHistorique(InfoCourse? c) {
    if (c == null || !c.terminee || c.reference.isEmpty) return;
    _enregistrerHistorique(c);
  }

  bool _fenetreOuverte(InfoCourse c, DateTime maintenant) {
    final DateTime? d = CalendrierLectures.depart(c, maintenant);
    if (d == null || !maintenant.isBefore(d)) return false;

    for (final MapEntry<String, Duration> p in _periodes.entries) {
      if (_figees.contains(p.key)) continue;
      final DateTime periode = d.subtract(p.value);
      final DateTime debut =
          periode.subtract(const Duration(minutes: _avanceRecherche));
      final DateTime fin =
          periode.add(const Duration(minutes: _graceRecherche));
      if (!maintenant.isBefore(debut) && maintenant.isBefore(fin)) {
        return true;
      }
    }

    for (final int m in _minutesDM) {
      if (_dmTraitees.contains(m)) continue;
      final DateTime moment = d.subtract(Duration(minutes: m));
      final DateTime debut =
          moment.subtract(const Duration(minutes: _avanceDM));
      final DateTime fin = moment.add(const Duration(minutes: _graceDM));
      if (!maintenant.isBefore(debut) && maintenant.isBefore(fin)) {
        return true;
      }
    }
    return false;
  }

  InfoCourse? _courseVigueur() {
    final InfosJour? i = infos;
    if (i == null) return null;
    final int n = numeroCourseVigueur(i);
    final InfoCourse? c = n == 1 ? i.course1 : i.course2;
    if (c == null || c.terminee) return null;
    return c;
  }

  Future<void> _cycle({bool avecLonaci = true, bool manuel = false}) async {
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

    await _passageSites(forcer: manuel);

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

  Future<void> _passageSites({bool forcer = false}) async {
    final InfosJour? i = infos;
    if (i == null || (i.course1 == null && i.course2 == null)) return;

    if (!forcer) {
      final InfoCourse? c = _courseVigueur();
      if (c == null || !_fenetreOuverte(c, DateTime.now())) {
        _prevenir();
        return;
      }
    }

    _sitesEnCours = true;
    _etape(2, EtatEtape.enCours, 'Lecture des sites…');
    _prevenir();
    try {
      await suivi.lancer(i);
    } finally {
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
    _majToca(numeroCourseVigueur(i));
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
    _dernierClassement = const [];
    _toca = const [];
    _sauver();
  }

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
        if (_dernierClassement.isNotEmpty) {
          _lignes[p.key] = p.key == 'H1'
              ? _basesH1(_dernierClassement)
              : _sixChevaux(_dernierClassement);
        }
        _figees.add(p.key);
      }
    }
    _sauver();
  }

  void _programmerPeriodes() {
    _minuteurPeriode?.cancel();
    final InfoCourse? c = _courseVigueur();
    if (c == null || _arrete) return;
    final DateTime maintenant = DateTime.now();
    final DateTime? d = CalendrierLectures.depart(c, maintenant);
    if (d == null) return;

    DateTime? quand;
    bool passage = false;
    for (final MapEntry<String, Duration> p in _periodes.entries) {
      if (_figees.contains(p.key)) continue;
      final DateTime periode = d.subtract(p.value);
      final DateTime lancement =
          periode.subtract(const Duration(minutes: _avanceRecherche));
      final DateTime evenement;
      final bool estPassage;
      if (lancement.isAfter(maintenant)) {
        evenement = lancement;
        estPassage = true;
      } else if (periode.isAfter(maintenant)) {
        evenement = periode;
        estPassage = false;
      } else if (periode
          .add(const Duration(minutes: _graceRecherche))
          .isAfter(maintenant)) {
        evenement = maintenant;
        estPassage = true;
      } else {
        continue;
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
    void _finPassage() {
    final InfoCourse? c = _courseVigueur();
    if (c == null) return;
    final InfosJour? i = infos;
    if (i == null) return;
    final int n = numeroCourseVigueur(i);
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
    _majToca(n);
    _sauver();
  }

  void _ecrire(String cle, int n, InfoCourse c) {
    final List<int> cl = _classement(n);
    if (cl.isEmpty) return;
    _dernierClassement = cl;
    _lignes[cle] = cle == 'H1' ? _basesH1(cl) : _sixChevaux(cl);
    _figees.add(cle);
    _etape(3, EtatEtape.terminee,
        'Synthèse sur ${suivi.complets(n)} sites · ${c.reference}');
  }

  Set<int> _exclus(int n) {
    final InfosJour? i = infos;
    if (i == null) return {};
    final InfoCourse? c = n == 1 ? i.course1 : i.course2;
    return c == null ? {} : c.nonPartants.toSet();
  }

  List<int> _classement(int n) {
    final Set<int> exclus = _exclus(n);
    return suivi.classement(n).where((k) => !exclus.contains(k)).toList();
  }

  // Ligne « Outsider · Toca » : numéros cités par au moins 2 sites, hors de tous
  // les numéros déjà proposés (synthèse et lignes DM, H1, H2, H3), classés par
  // nombre de sites qui les citent (6 au maximum). Recalculée à chaque passage.
  void _majToca(int n) {
    if (suivi.complets(n) < 1) return;
    final Set<int> retenus = _classement(n).take(6).toSet();
    for (final String k in ['DM', 'H1', 'H2', 'H3']) {
      for (final List<int> g in _lignes[k] ?? const <List<int>>[]) {
        retenus.addAll(g);
      }
    }
    final Map<int, int> comptes = suivi.comptes(n);
    final List<int> hors = comptes.entries
        .where((e) => e.value >= 2 && !retenus.contains(e.key))
        .map((e) => e.key)
        .toList()
      ..sort((a, b) {
        final int parCompte = comptes[b]!.compareTo(comptes[a]!);
        if (parCompte != 0) return parCompte;
        return a.compareTo(b);
      });
    _toca = hors.take(6).toList();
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

  List<List<int>> _basesH1(List<int> cl) => [
        cl.take(1).toList(),
        cl.skip(1).take(2).toList(),
        cl.skip(3).take(3).toList(),
      ];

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

    final List<int> aVenir = _minutesDM
        .where((m) => !_dmTraitees.contains(m))
        .where((m) => d.subtract(Duration(minutes: m)).isAfter(maintenant))
        .toList()
      ..sort((a, b) => b.compareTo(a));
    for (final int m in _minutesDM) {
      if (!_dmTraitees.contains(m) &&
          !d.subtract(Duration(minutes: m)).isAfter(maintenant)) {
        _dmTraitees.add(m);
      }
    }
    if (aVenir.isEmpty) return;

    final int m = aVenir.first;
    final DateTime moment = d.subtract(Duration(minutes: m));
    final DateTime lancement =
        moment.subtract(const Duration(minutes: _avanceDM));
    final DateTime debut =
        lancement.isAfter(maintenant) ? lancement : maintenant;

    _minuteurDM = Timer(debut.difference(maintenant), () {
      _passageDM(m);
    });
  }

  Future<void> _passageDM(int m) async {
    if (_arrete) return;
    if (enCours) {
      _minuteurDM = Timer(const Duration(minutes: 1), () => _passageDM(m));
      return;
    }
    final InfoCourse? c = _courseVigueur();
    final InfosJour? i = infos;
    if (c == null || i == null) return;
    final int n = numeroCourseVigueur(i);

    enCours = true;
    _dmTravail = true;
    _prevenir();

    _passageSites();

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

  void _programmerTardifs() {
    if (_arrete) return;
    if (_minuteurTardif?.isActive ?? false) return;
    final InfoCourse? c = _courseVigueur();
    final InfosJour? i = infos;
    if (c == null || i == null) return;
    final int n = numeroCourseVigueur(i);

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

  Future<void> _relireTardifs(int n) async {
    if (_arrete || _sitesEnCours) return;
    final InfosJour? i = infos;
    final InfoCourse? c = _courseVigueur();
    if (i == null || c == null) return;
    if (!_fenetreOuverte(c, DateTime.now())) return;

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
    _majToca(n);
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

    // Dès que l'arrivée est affichée, la course est enregistrée dans l'historique
    _verifierHistorique(infos?.course1);
    _verifierHistorique(infos?.course2);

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
