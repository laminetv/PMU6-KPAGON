import 'dart:async';
import 'package:flutter/foundation.dart';
import 'calendrier_lectures.dart';
import 'lecteur_site.dart';
import 'suivi_sites.dart';

// Gère les lectures :
// 1. lecture complète (LONACI + sites) au démarrage, aux heures prévues
//    (10 minutes avant H4, H3, H2, H1, puis toutes les 10 minutes à partir
//    de 45 minutes avant le départ) et à chaque appui sur l'actualisation ;
// 2. dès le départ d'une course, lecture de la LONACI toutes les 30 secondes
//    jusqu'à ce que l'arrivée soit publiée.
class Planificateur extends ChangeNotifier {
  Planificateur(this.lecteur, this.suivi);

  final LecteurSite lecteur;
  final SuiviSites suivi;

  InfosJour? infos;
  bool enCours = false;
  String message = '';

  Timer? _minuteurLectures;
  Timer? _minuteurResultat;
  Timer? _minuteurDepart;
  bool _arrete = false;
  String _jour = '';

  // L'icône d'actualisation tourne pendant une lecture
  // et tant qu'un résultat est attendu
  bool get actualise => enCours || attendResultat;

  // Une course est partie et son arrivée n'est pas encore affichée
  bool get attendResultat {
    final InfosJour? i = infos;
    if (i == null) return false;
    final DateTime maintenant = DateTime.now();
    for (final InfoCourse? c in [i.course1, i.course2]) {
      if (c == null || c.terminee) continue;
      final DateTime? d = CalendrierLectures.depart(c, maintenant);
      if (d == null) continue;
      if (maintenant.isBefore(d)) continue;
      // On abandonne 6 heures après le départ (course annulée par exemple)
      if (maintenant.difference(d) > const Duration(hours: 6)) continue;
      return true;
    }
    return false;
  }

  void demarrer() {
    _cycleComplet();
  }

  // Utilisé par le bouton d'actualisation : fonctionne à tout moment
  Future<void> forcer() => _cycleComplet();

  Future<void> _cycleComplet() async {
    if (enCours) return;
    enCours = true;
    message = 'Lecture en cours…';
    _prevenir();

    final bool lonaciOk = await _lireLonaci();

    final InfosJour? i = infos;
    if (i != null && (i.course1 != null || i.course2 != null)) {
      await suivi.lancer(i);
    }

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

    enCours = false;
    _prevenir();
    _programmerDepart();
    _surveillerResultat();
  }

  // Lit la LONACI et complète ce qui est déjà connu
  Future<bool> _lireLonaci() async {
    final String jour = dateDuJour();
    if (jour != _jour) {
      _jour = jour;
      infos = null; // nouveau jour : on repart de zéro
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
    // Plus de lecture prévue aujourd'hui : demain à 6h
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
    _cycleComplet();
  }

  // Recherche du résultat : lecture de la LONACI toutes les 30 secondes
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
    _prevenir();
    await _lireLonaci();
    enCours = false;
    _prevenir();
    _programmerDepart();
    _surveillerResultat();
  }

  // À l'heure de départ de la prochaine course, la recherche du résultat démarre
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
