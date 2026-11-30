import 'dart:async';
import 'package:flutter/foundation.dart';
import 'lecteur_site.dart';

// Gère les tentatives : essai au démarrage, puis toutes les heures pile
// (6h, 7h, 8h...) tant que les 2 courses ne sont pas trouvées.
// Dès que c'est réussi, prochaine lecture le lendemain à 6h.
class Planificateur extends ChangeNotifier {
  Planificateur(this.lecteur);

  final LecteurSite lecteur;

  InfosJour? infos;
  bool enCours = false;
  String message = '';

  Timer? _minuteur;
  bool _arrete = false;

  void demarrer() {
    _tenter();
  }

  // Utilisé par le bouton de rafraîchissement
  Future<void> forcer() => _tenter();

  Future<void> _tenter() async {
    if (enCours) return;
    enCours = true;
    message = 'Lecture en cours…';
    _prevenir();

    try {
      final InfosJour resultat = await lecteur.lire();
      infos = resultat;
      if (resultat.complet) {
        _programmer(_demainSixHeures());
        message = 'Courses trouvées';
      } else {
        final DateTime suite = _heureSuivante();
        _programmer(suite);
        message = 'Courses incomplètes, nouvel essai à ${_heure(suite)}';
      }
    } catch (_) {
      final DateTime suite = _heureSuivante();
      _programmer(suite);
      message = 'Site non lu, nouvel essai à ${_heure(suite)}';
    } finally {
      enCours = false;
      _prevenir();
    }
  }

  void _programmer(DateTime quand) {
    _minuteur?.cancel();
    Duration attente = quand.difference(DateTime.now());
    if (attente.isNegative) attente = const Duration(minutes: 1);
    _minuteur = Timer(attente, _tenter);
  }

  DateTime _heureSuivante() {
    final DateTime n = DateTime.now();
    return DateTime(n.year, n.month, n.day, n.hour + 1);
  }

  DateTime _demainSixHeures() {
    final DateTime n = DateTime.now();
    return DateTime(n.year, n.month, n.day + 1, 6);
  }

  String _heure(DateTime d) {
    final String minutes = d.minute.toString().padLeft(2, '0');
    return '${d.hour}h$minutes';
  }

  void _prevenir() {
    if (!_arrete) notifyListeners();
  }

  @override
  void dispose() {
    _arrete = true;
    _minuteur?.cancel();
    super.dispose();
  }
}
