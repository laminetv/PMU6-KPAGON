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

  // Ligne « Outsider · Toca » : numéros hors synthèse et hors lignes DM, H1, H2, H3
  List<int> _toca = const [];
  // Toca est figée dès que H1 est écrite : plus de recalcul, historique possible
  bool _tocaFigee = false;

  // Course dont les ovales restent affichés jusqu'à son archivage
  InfoCourse? _suivie;
  int _tentatives = 0;
  final Set<String> _archivees = {};
  final Set<String> _sansArrivee = {};

  // File des écritures d'historique, traitées une à la suite de l'autre
  Future<bool> _fileHistorique = Future<bool>.value(true);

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
  Timer? _minuteurArrivee;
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

  // Contrôles de l'arrivée, en minutes après le départ
  static const List<int> _decalagesArrivee = [10, 15, 20];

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
      _tocaFigee = m['tocaFigee'] as bool? ?? false;
      final dynamic s = m['suivie'];
      _suivie =
          s == null ? null : _depuisJson(Map<String, dynamic>.from(s as Map));
      _tentatives = m['tentatives'] as int? ?? 0;
      _archivees
        ..clear()
        ..addAll(List<String>.from(m['archivees'] as List? ?? const []));
      _sansArrivee
        ..clear()
        ..addAll(List<String>.from(m['sansArrivee'] as List? ?? const []));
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
          'tocaFigee': _tocaFigee,
          'suivie': _suivie == null ? null : _versJson(_suivie!),
          'tentatives': _tentatives,
          'archivees': _archivees.toList(),
          'sansArrivee': _sansArrivee.toList(),
        }),
      );
    } catch (_) {}
  }

  static String _jourIso([DateTime? d]) {
    final DateTime n = d ?? DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }

  String _cle(InfoCourse c) => '${dateDuJour()}|${c.reference}';

  int _minutesDe(String heure) {
    final RegExpMatch? m = RegExp(r'(\d{1,2})h(\d{2})').firstMatch(heure);
    if (m == null) return 9999;
    return int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
  }

  InfoCourse? _trouver(InfosJour i, String ref) {
    if (ref.isEmpty) return null;
    for (final InfoCourse? c in [i.course1, i.course2]) {
      if (c != null && c.reference == ref) return c;
    }
    return null;
  }

  // Ovales et historique : la course en attente garde sa place en zone 1
  // jusqu'à son archivage, la suivante s'affiche après.
  void _appliquerLecture(InfosJour lu) {
    final InfoCourse? s = _suivie;
    if (s == null) {
      final InfosJour? ancien = infos;
      infos = ancien == null ? lu : ancien.fusionner(lu);
      return;
    }
    final InfoCourse? vu = _trouver(lu, s.reference);
    final InfoCourse courante = vu == null ? s : s.fusionner(vu);
    InfoCourse? autre;
    for (final InfoCourse? c in [lu.course1, lu.course2]) {
      if (c != null && c.reference != s.reference) {
        autre = c;
        break;
      }
    }
    _suivie = courante;
    final List<InfoCourse> paire = [courante, if (autre != null) autre];
    paire.sort((a, b) => _minutesDe(a.heure).compareTo(_minutesDe(b.heure)));
    infos = InfosJour(
      course1: paire[0],
      course2: paire.length > 1 ? paire[1] : null,
    );
  }

  // Une arrivée tardive complète l'entrée déjà archivée sans arrivée
  void _completerSansArrivee() {
    final InfosJour? i = infos;
    if (i == null || _sansArrivee.isEmpty) return;
    for (final InfoCourse? c in [i.course1, i.course2]) {
      if (c == null || !c.terminee) continue;
      final String cle = _cle(c);
      if (!_sansArrivee.contains(cle)) continue;
      _ecrireHistorique({'cle': cle, 'arrivee': c.arrivee}).then((ok) {
        if (ok) _sansArrivee.remove(cle);
      });
    }
  }

  // Écritures d'historique à la suite les unes des autres. Renvoie true seulement
  // si l'écriture a réussi.
  Future<bool> _ecrireHistorique(Map<String, dynamic> e) {
    final Future<bool> suite =
        _fileHistorique.then((_) => _ecrireHistoriqueUne(e));
    _fileHistorique = suite;
    return suite;
  }

  Future<bool> _ecrireHistoriqueUne(Map<String, dynamic> e) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<dynamic> liste = jsonDecode(
              prefs.getString(_cleHistorique) ?? '[]') as List<dynamic>;

      final int i = liste.indexWhere((x) => (x as Map)['cle'] == e['cle']);
      if (i >= 0) {
        // Entrée déjà créée au départ : on complète l'arrivée et les lignes
        if ((e['arrivee'] as List).isNotEmpty) {
          (liste[i] as Map)['arrivee'] = e['arrivee'];
        }
        if (e.containsKey('lignes')) {
          (liste[i] as Map)['lignes'] = e['lignes'];
        }
      } else if (e.containsKey('jour')) {
        liste.add(e);
      }

      final DateTime limite =
          DateTime.now().subtract(const Duration(days: _joursHistorique));
      liste.removeWhere((x) {
        final DateTime? d =
            DateTime.tryParse(((x as Map)['jour'] as String?) ?? '');
        return d == null || d.isBefore(limite);
      });

      await prefs.setString(_cleHistorique, jsonEncode(liste));
      return true;
    } catch (err) {
      message = 'Historique non enregistré : $err';
      _prevenir();
      return false;
    }
  }

  // Entrée d'historique d'une course : créée au départ, complétée à l'arrivée.
  // La ligne Outsider · Toca n'est enregistrée qu'une fois figée (fin de H1).
  Map<String, dynamic> _entree(InfoCourse c, {required bool avecArrivee}) => {
        'cle': _cle(c),
        'jour': _jourIso(),
        'heure': c.heure,
        'reference': c.reference,
        'arrivee': avecArrivee ? c.arrivee : <int>[],
        'lignes': {
          for (final String k in ['DM', 'H1', 'H2', 'H3'])
            k: _lignes[k] ?? const <List<int>>[],
          'TOCA': _tocaFigee && _toca.isNotEmpty
              ? [_toca]
              : const <List<int>>[],
        },
      };

  // Crée l'entrée dès que la course devient la course suivie
  void _creerEntree(InfoCourse c) {
    _ecrireHistorique(_entree(c, avecArrivee: false));
  }

  // Crée à la réception de LONACI l'entrée de chaque course transmise, sans pronostics
  void _creerEntreesCaptees(InfosJour lu) {
    for (final InfoCourse? c in [lu.course1, lu.course2]) {
      if (c == null || _archivees.contains(_cle(c))) continue;
      if (_suivie != null && c.reference == _suivie!.reference) continue;
      _ecrireHistorique({
        'cle': _cle(c),
        'jour': _jourIso(),
        'heure': c.heure,
        'reference': c.reference,
        'arrivee': <int>[],
      });
    }
  }

  // Met à jour les lignes de la course suivie (sans toucher à l'arrivée)
  void _majEntree() {
    final InfoCourse? s = _suivie;
    if (s == null) return;
    _ecrireHistorique(_entree(s, avecArrivee: false));
  }

  // Enregistre la course en attente. Les ovales ne sont vidés qu'après
  // une écriture réussie de l'historique.
  Future<bool> _archiver({required bool avecArrivee}) async {
    final InfoCourse? s = _suivie;
    if (s == null) return false;
    final String cle = _cle(s);
    final bool ecrit =
        await _ecrireHistorique(_entree(s, avecArrivee: avecArrivee));
    if (!ecrit) return false;

    _archivees.add(cle);
    if (!avecArrivee) _sansArrivee.add(cle);
    _suivie = null;
    _tentatives = 0;
    _minuteurArrivee?.cancel();
    _reinitialiser();
    return true;
  }

  // Prend pour course en attente la première course non archivée, et crée son entrée
  bool _adopter() {
    final InfosJour? i = infos;
    if (i == null || _suivie != null) return false;
    for (final InfoCourse? c in [i.course1, i.course2]) {
      if (c == null || _archivees.contains(_cle(c))) continue;
      _suivie = c;
      _tentatives = 0;
      _creerEntree(c);
      return true;
    }
    return false;
  }

  Future<void> _verifierArchivage() async {
    for (int g = 0; g < 4; g++) {
      final InfoCourse? s = _suivie;
      if (s != null) {
        if (s.terminee) {
          if (!await _archiver(avecArrivee: true)) break;
        } else if (_tentatives >= _decalagesArrivee.length) {
          if (!await _archiver(avecArrivee: false)) break;
        } else {
          break;
        }
      } else if (!_adopter()) {
        break;
      }
    }
    _programmerArrivee();
  }

  void _programmerArrivee() {
    _minuteurArrivee?.cancel();
    final InfoCourse? s = _suivie;
    if (s == null || _arrete || _tentatives >= _decalagesArrivee.length) return;
    final DateTime maintenant = DateTime.now();
    final DateTime? d = CalendrierLectures.depart(s, maintenant);
    if (d == null) return;
    final DateTime quand =
        d.add(Duration(minutes: _decalagesArrivee[_tentatives]));
    Duration attente = quand.difference(maintenant);
    if (attente.isNegative) attente = Duration.zero;
    _minuteurArrivee = Timer(attente, _tentativeArrivee);
  }

  Future<void> _tentativeArrivee() async {
    if (_arrete) return;
    if (enCours) {
      _minuteurArrivee = Timer(const Duration(seconds: 30), _tentativeArrivee);
      return;
    }
    if (_suivie == null) return;

    enCours = true;
    lectureLonaci = true;
    _tentatives++;
    _prevenir();

    await _lireLonaci();
    lectureLonaci = false;

    enCours = false;
    _prevenir();
    _programmerArrivee();
    _programmerDepart();
    _programmerPeriodes();
    _programmerDM();
    _programmerTardifs();
    _sauver();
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
    _programmerArrivee();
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
      _suivie = null;
      _tentatives = 0;
      _archivees.clear();
      _sansArrivee.clear();
      _minuteurArrivee?.cancel();
      _reinitialiser();
      _refSynthese = '';
    }
    try {
      final InfosJour lu = await lecteur.lire();
      _appliquerLecture(lu);
      _creerEntreesCaptees(lu);
      _completerSansArrivee();
      await _verifierArchivage();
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
    _tocaFigee = false;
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
        if (p.key == 'H1') _tocaFigee = true;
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
    _majEntree();
  }

  void _ecrire(String cle, int n, InfoCourse c) {
    final List<int> cl = _classement(n);
    if (cl.isEmpty) return;
    _dernierClassement = cl;
    _lignes[cle] = cle == 'H1' ? _basesH1(cl) : _sixChevaux(cl);
    _figees.add(cle);
    if (cle == 'H1') {
      _majToca(n);
      _tocaFigee = true;
    }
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

  // Ligne « Outsider · Toca » : numéros hors synthèse et hors lignes DM, H1, H2,
  // H3, classés par nombre de sites qui les citent (2 ou plus d'abord, puis 1),
  // 6 au maximum. Recalculée à chaque passage tant qu'elle n'est pas figée (fin de H1).
  void _majToca(int n) {
    if (_tocaFigee || suivi.complets(n) < 1) return;
    final Set<int> retenus = _classement(n).take(6).toSet();
    for (final String k in ['DM', 'H1', 'H2', 'H3']) {
      for (final List<int> g in _lignes[k] ?? const <List<int>>[]) {
        retenus.addAll(g);
      }
    }
    final Map<int, int> comptes = suivi.comptes(n);
    final List<int> candidats = comptes.keys
        .where((k) => !retenus.contains(k))
        .toList()
      ..sort((a, b) {
        final int parCompte = comptes[b]!.compareTo(comptes[a]!);
        if (parCompte != 0) return parCompte;
        return a.compareTo(b);
      });
    _toca = candidats.take(6).toList();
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
    _majEntree();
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
      _programmerArrivee();
      _programmerDepart();
    });
  }

  void _prevenir() {
    if (!_arrete) notifyListeners();
  }

  Map<String, dynamic> _versJson(InfoCourse c) => {
        'reference': c.reference,
        'hippodrome': c.hippodrome,
        'nom': c.nom,
        'heure': c.heure,
        'discipline': c.discipline,
        'distance': c.distance,
        'partants': c.partants,
        'arrivee': c.arrivee,
        'nonPartants': c.nonPartants,
      };

  InfoCourse _depuisJson(Map<String, dynamic> m) => InfoCourse(
        reference: m['reference'] as String,
        hippodrome: m['hippodrome'] as String,
        nom: m['nom'] as String,
        heure: m['heure'] as String,
        discipline: m['discipline'] as String,
        distance: m['distance'] as String,
        partants: m['partants'] as String,
        arrivee: List<int>.from(m['arrivee'] as List),
        nonPartants: List<int>.from(m['nonPartants'] as List),
      );

  @override
  void dispose() {
    _arrete = true;
    _minuteurLectures?.cancel();
    _minuteurArrivee?.cancel();
    _minuteurDepart?.cancel();
    _minuteurPeriode?.cancel();
    _minuteurDM?.cancel();
    _minuteurChangementDM?.cancel();
    _minuteurTardif?.cancel();
    super.dispose();
  }
}
