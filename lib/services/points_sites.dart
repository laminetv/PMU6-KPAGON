import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'lecteur_site.dart';

class PointsSites extends ChangeNotifier {
  PointsSites._();

  static final PointsSites instance = PointsSites._();

  static const String _cle = 'points_v2';
  static const int _coursesCycle = 40;
  static const int _coursesAmorcage = 14;
  static const int _nombreRetenus = 7;

  final Map<String, int> _points = {};
  final Map<String, int> _reponses = {};
  final Map<String, List<int>> _pronos = {};
  final Set<String> _comptees = {};
  final Set<String> _sitesVus = {};
  int _nbCourses = 0;
  int _nbAmorce = 0;
  List<String>? _retenus;
  bool _premierCycle = true;
  bool _charge = false;

  int points(String site) => _points[site] ?? 0;

  int reponses(String site) => _reponses[site] ?? 0;

  bool get selectionFaite =>
      _retenus != null && _sitesVus.length > _nombreRetenus;

  bool estRetenu(String site) {
    if (_retenus == null || _sitesVus.length <= _nombreRetenus) return true;
    return _retenus!.contains(site);
  }

  Future<void> charger() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? brut = prefs.getString(_cle);
      if (brut != null) {
        final Map<String, dynamic> m = jsonDecode(brut) as Map<String, dynamic>;
        _points
          ..clear()
          ..addAll(Map<String, int>.from(m['points'] as Map));
        _reponses
          ..clear()
          ..addAll(Map<String, int>.from(m['reponses'] as Map? ?? {}));
        _pronos
          ..clear()
          ..addAll((m['pronos'] as Map).map((k, v) =>
              MapEntry(k as String, List<int>.from(v as List))));
        _comptees
          ..clear()
          ..addAll(List<String>.from(m['comptees'] as List));
        _sitesVus
          ..clear()
          ..addAll(List<String>.from(m['sitesVus'] as List));
        _nbCourses = m['nbCourses'] as int? ?? 0;
        _nbAmorce = m['nbAmorce'] as int? ?? _nbCourses;
        final dynamic r = m['retenus'];
        _retenus = r == null ? null : List<String>.from(r as List);
        _premierCycle = m['premierCycle'] as bool? ?? (_retenus == null);
      }
    } catch (_) {}
    _charge = true;
    notifyListeners();
  }

  Future<void> enregistrerProno(
      String reference, String site, List<int> numeros) async {
    if (reference.isEmpty || numeros.length < 6) return;
    _sitesVus.add(site);
    _pronos['${dateDuJour()}|$reference|$site'] = numeros.take(6).toList();
    await _sauver();
  }

  Future<void> compterArrivees(InfosJour infos) async {
    if (!_charge) return;
    final String jour = dateDuJour();
    bool change = false;
    for (final InfoCourse? c in [infos.course1, infos.course2]) {
      if (c == null || !c.terminee || c.reference.isEmpty) continue;
      final String ref = '$jour|${c.reference}';
      if (_comptees.contains(ref)) continue;
      final List<int> arrivee6 = c.arrivee.take(6).toList();
      final String prefixe = '$ref|';
      final List<String> cles =
          _pronos.keys.where((k) => k.startsWith(prefixe)).toList();
      for (final String cle in cles) {
        final String site = cle.substring(prefixe.length);
        final int gagnes = _pointsPour(_pronos[cle]!, arrivee6);
        _points[site] = (_points[site] ?? 0) + gagnes;
        _reponses[site] = (_reponses[site] ?? 0) + 1;
        _pronos.remove(cle);
      }
      _comptees.add(ref);
      _nbCourses++;
      if (_premierCycle) {
        _nbAmorce++;
        _selectionner();
        if (_nbAmorce >= _coursesAmorcage) _premierCycle = false;
      }
      _pronos.removeWhere((k, _) => !k.startsWith('$jour|'));
      if (_nbCourses >= _coursesCycle) _clore();
      change = true;
    }
    if (change) {
      await _sauver();
      notifyListeners();
    }
  }

  static int _pointsPour(List<int> prono, List<int> arrivee6) {
    final List<int> top3 = arrivee6.take(3).toList();
    final List<int> dans6 =
        prono.where((n) => arrivee6.contains(n)).toList();
    int total = 0;
    for (final int n in dans6) {
      if (top3.contains(n) && dans6.length >= 2) {
        total += 2;
      } else {
        total += 1;
      }
    }
    return total;
  }

  void _selectionner() {
    final List<String> vus = _sitesVus.toList();
    if (vus.length <= _nombreRetenus) {
      _retenus = vus;
      return;
    }
    final Map<String, int> ordre = {
      for (int i = 0; i < vus.length; i++) vus[i]: i,
    };
    vus.sort((a, b) {
      final int parPoints = (_points[b] ?? 0).compareTo(_points[a] ?? 0);
      if (parPoints != 0) return parPoints;
      return ordre[a]!.compareTo(ordre[b]!);
    });
    _retenus = vus.take(_nombreRetenus).toList();
  }

  void _clore() {
    _premierCycle = false;
    _selectionner();
    _points.clear();
    _reponses.clear();
    _nbCourses = 0;
    _nbAmorce = 0;
  }

  Future<void> _sauver() async {
    if (!_charge) return;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cle,
        jsonEncode({
          'points': _points,
          'reponses': _reponses,
          'pronos': _pronos,
          'comptees': _comptees.toList(),
          'sitesVus': _sitesVus.toList(),
          'nbCourses': _nbCourses,
          'nbAmorce': _nbAmorce,
          'retenus': _retenus,
          'premierCycle': _premierCycle,
        }),
      );
    } catch (_) {}
  }
}
