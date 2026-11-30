import 'package:flutter/foundation.dart';
import '../models/site.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';

// Suit l'état (la couleur du cercle) de chaque site lu par l'application :
// bleu = chargement, vert = pronostic recueilli,
// rouge = site accessible sans pronostic, gris = site inaccessible
class SuiviSites extends ChangeNotifier {
  SuiviSites(this.lecteurs) {
    // Au départ, les sites lus attendent : bleu
    for (final LecteurPronostic l in lecteurs) {
      _etats[l.nomSite] = EtatSite.inconnu;
    }
  }

  final List<LecteurPronostic> lecteurs;
  final Map<String, EtatSite> _etats = {};
  bool _enCours = false;
  bool _arrete = false;

  // Renvoie null si le site n'est pas lu par l'application
  EtatSite? etat(String nomSite) => _etats[nomSite];

  Future<void> lancer(InfosJour infos) async {
    if (_enCours) return;
    _enCours = true;

    final DateTime date = DateTime.now();
    final List<InfoCourse> courses = [
      if (infos.course1 != null) infos.course1!,
      if (infos.course2 != null) infos.course2!,
    ];

    // Tous les sites passent en bleu pendant la récupération
    for (final LecteurPronostic l in lecteurs) {
      _etats[l.nomSite] = EtatSite.inconnu;
    }
    _prevenir();

    await Future.wait(lecteurs.map((l) async {
      _etats[l.nomSite] = await _etatDuSite(l, courses, date);
      _prevenir();
    }));

    _enCours = false;
  }

  Future<EtatSite> _etatDuSite(
    LecteurPronostic lecteur,
    List<InfoCourse> courses,
    DateTime date,
  ) async {
    try {
      final List<ResultatCourse> resultats =
          await Future.wait(courses.map((c) => lecteur.lire(c, date)));

      if (resultats.isEmpty) return EtatSite.accessibleSansPronostic;
      if (resultats.any((r) => r.etat == EtatSite.inaccessible)) {
        return EtatSite.inaccessible;
      }
      if (resultats.every((r) => r.etat == EtatSite.accessibleAvecPronostic)) {
        return EtatSite.accessibleAvecPronostic;
      }
      return EtatSite.accessibleSansPronostic;
    } catch (_) {
      return EtatSite.inaccessible;
    }
  }

  void _prevenir() {
    if (!_arrete) notifyListeners();
  }

  @override
  void dispose() {
    _arrete = true;
    super.dispose();
  }
}
