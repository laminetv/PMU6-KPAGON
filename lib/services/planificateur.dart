import 'dart:async';
import 'package:flutter/foundation.dart';
import 'calendrier_lectures.dart';
import 'lecteur_site.dart';
import 'suivi_sites.dart';

// Lance les lectures : une au démarrage, une à chaque heure prévue
// (10 minutes avant H4, H3, H2, H1, puis toutes les 10 minutes
// à partir de 45 minutes avant le départ), et une à chaque appui
// sur le bouton d'actualisation.
class Planificateur extends ChangeNotifier {
  Planificateur(this.lecteur, this.suivi);

  final LecteurSite lecteur;
  final SuiviSites suivi;

  InfosJour? infos;
  bool enCours = false;
  String message = '';

  Timer? _minuteur;
  bool _arrete = false;

  void demarrer() {
    _cycle();
  }

  // Utilisé par le bouton d'actualisation : fonctionne à tout moment
  Future<void> forcer() => _cycle();

  Future<void> _cycle() async {
    if (enCours) return;
    enCours = true;
    message = 'Lecture en cours…';
    _prevenir();

    bool lonaciOk = true;
    try {
      infos = await lecteur.lire();
    } catch (_) {
      lonaciOk = false;
    }

    final InfosJour? i = infos;
    if (i != null && (i.course1 != null || i.course2 != null)) {
      await suivi.lancer(i);
    }

    final DateTime suivante = _suivante(lonaciOk);
    _programmer(suivante);
    final String quand = '${suivante.hour}h${suivante.minute.toString().padLeft(2, '0')}';
    if (!lonaciOk) {
      message = 'Site non lu, nouvel essai à $quand';
    } else if (infos?.complet == true) {
      message = 'Courses trouvées, prochaine lecture à $quand';
    } else {
      message = 'Courses incomplètes, prochaine lecture à $quand';
    }

    enCours = false;
    _prevenir();
  }

  DateTime _suivante(bool lonaciOk) {
    final DateTime maintenant = DateTime.now();
    if (!lonaciOk || infos == null) {
      return maintenant.add(const Duration(minutes: 10));
    }
    final DateTime? prochaine =
        CalendrierLectures.prochaine(infos!, maintenant);
    if (prochaine != null) return prochaine;
    // Plus de lecture prévue aujourd'hui : demain à 6h
    return DateTime(maintenant.year, maintenant.month, maintenant.day + 1, 6);
  }

  void _programmer(DateTime quand) {
    _minuteur?.cancel();
    Duration attente = quand.difference(DateTime.now());
    if (attente.isNegative) attente = const Duration(minutes: 1);
    _minuteur = Timer(attente, _cycle);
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
