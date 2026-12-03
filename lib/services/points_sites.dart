import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'lecteur_site.dart';

// Points des sites : pour chaque course terminée, on compte combien de chevaux
// pronostiqués par le site sont présents dans l'arrivée. Cycle de 14 jours.
class PointsSites extends ChangeNotifier {
  PointsSites._();

  static final PointsSites instance = PointsSites._();

  static const String _cle = 'points_v1';
  static const int _joursCycle = 14;

  DateTime _debut = DateTime.now();
  final Map<String, int> _points = {};
  // Clé « jour|référence|site » -> 6 numéros pronostiqués pour cette course
  final Map<String, List<int>> _pronos = {};
  // « jour|référence » déjà comptées : évite un double comptage
  final Set<String> _comptees = {};
  // Vrai une fois les données sauvegardées relues : tant que ce n'est pas le cas, rien n'est écrit
  bool _charge = false;

  int points(String site) => _points[site] ?? 0;

  Future<void> charger() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? brut = prefs.getString(_cle);
      if (brut != null) {
        final Map<String, dynamic> m = jsonDecode(brut) as Map<String, dynamic>;
        _debut = DateTime.parse(m['debut'] as String);
        _points
          ..clear()
          ..addAll(Map<String, int>.from(m['points'] as Map));
        _pronos
          ..clear()
          ..addAll((m['pronos'] as Map).map((k, v) =>
              MapEntry(k as String, List<int>.from(v as List))));
        _comptees
          ..clear()
          ..addAll(List<String>.from(m['comptees'] as List));
      }
    } catch (_) {
      // Données illisibles : on repart de zéro
    }
    _charge = true;
    verifierCycle();
    notifyListeners();
  }

  // Remet les points à zéro au bout de 14 jours
  void verifierCycle() {
    if (DateTime.now().difference(_debut).inDays < _joursCycle) return;
    _points.clear();
    _debut = DateTime.now();
    _sauver();
    notifyListeners();
  }

  // Appelé à chaque lecture d'un site qui a 6 numéros : la dernière lecture avant l'arrivée compte
  Future<void> enregistrerProno(
      String reference, String site, List<int> numeros) async {
    if (reference.isEmpty || numeros.length < 6) return;
    _pronos['${dateDuJour()}|$reference|$site'] = numeros.take(6).toList();
    await _sauver();
  }

  // Appelé quand une arrivée est connue : compte les numéros présents dans l'arrivée
  Future<void> compterArrivees(InfosJour infos) async {
    if (!_charge) return;
    final String jour = dateDuJour();
    bool change = false;
    for (final InfoCourse? c in [infos.course1, infos.course2]) {
      if (c == null || !c.terminee || c.reference.isEmpty) continue;
      final String ref = '$jour|${c.reference}';
      if (_comptees.contains(ref)) continue;
      final List<int> arrivee = c.arrivee;
      final String prefixe = '$ref|';
      final List<String> cles =
          _pronos.keys.where((k) => k.startsWith(prefixe)).toList();
      for (final String cle in cles) {
        final String site = cle.substring(prefixe.length);
        final int gagnes =
            _pronos[cle]!.where((n) => arrivee.contains(n)).length;
        _points[site] = (_points[site] ?? 0) + gagnes;
        _pronos.remove(cle);
      }
      _comptees.add(ref);
      // Les pronostics des autres jours ne servent plus
      _pronos.removeWhere((k, _) => !k.startsWith('$jour|'));
      change = true;
    }
    if (change) {
      await _sauver();
      notifyListeners();
    }
  }

  Future<void> _sauver() async {
    if (!_charge) return;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cle,
        jsonEncode({
          'debut': _debut.toIso8601String(),
          'points': _points,
          'pronos': _pronos,
          'comptees': _comptees.toList(),
        }),
      );
    } catch (_) {
      // Sauvegarde impossible : les points restent en mémoire pour cette session
    }
  }
}
