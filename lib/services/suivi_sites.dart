import 'package:flutter/foundation.dart';
import '../models/affichage_site.dart';
import '../models/site.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';

class _EtatLecture {
  EtatSite etat = EtatSite.inaccessible; // gris : en attente de lecture
  bool lu = false;
  bool enCours = false;
  List<int> c1 = const [];
  List<int> c2 = const [];
  DateTime? heure;
}

// Lit les sites un par un et garde, pour chacun, la couleur du cercle
// et les 6 numéros de son pronostic :
// gris = en attente ou inaccessible, bleu = lecture en cours,
// vert = pronostic recueilli, rouge = site accessible sans pronostic
class SuiviSites extends ChangeNotifier {
  SuiviSites(this.lecteurs) {
    for (final LecteurPronostic l in lecteurs) {
      _etats[l.nomSite] = _EtatLecture();
    }
  }

  final List<LecteurPronostic> lecteurs;
  final Map<String, _EtatLecture> _etats = {};
  bool _enCours = false;
  bool _arrete = false;

  // Renvoie null si le site n'est pas lu par l'application
  EtatSite? etat(String nomSite) => _etats[nomSite]?.etat;

  // Ce que la carte du site affiche sous son nom
  AffichageSite? affichage(Site site) {
    final _EtatLecture? e = _etats[site.nom];
    if (e == null) return null;
    if (e.enCours) return const AffichageSite(['Lecture en cours…']);
    if (!e.lu) return const AffichageSite(['En attente de lecture']);
    if (e.etat == EtatSite.inaccessible) {
      return AffichageSite(
          ['Pas pu obtenir de résultat'], _heure(e.heure));
    }
    return AffichageSite(
      [_ligne('C1', e.c1), _ligne('C2', e.c2)],
      _heure(e.heure),
    );
  }

  String _ligne(String nom, List<int> numeros) {
    return numeros.isEmpty
        ? '$nom : pas de résultat'
        : '$nom : ${numeros.join(' · ')}';
  }

  String? _heure(DateTime? d) {
    if (d == null) return null;
    return 'lu à ${d.hour}h${deux(d.minute)}';
  }

  // Lit les sites un par un, dans l'ordre de la liste
  Future<void> lancer(InfosJour infos) async {
    if (_enCours) return;
    _enCours = true;
    final DateTime date = DateTime.now();

    for (final LecteurPronostic l in lecteurs) {
      final _EtatLecture e = _etats[l.nomSite]!;
      e.enCours = true;
      e.etat = EtatSite.inconnu; // bleu
      _prevenir();

      try {
        final ResultatCourse? r1 =
            infos.course1 == null ? null : await l.lire(infos.course1!, date);
        final ResultatCourse? r2 =
            infos.course2 == null ? null : await l.lire(infos.course2!, date);
        e.c1 = r1?.numeros ?? const [];
        e.c2 = r2?.numeros ?? const [];
        e.etat = _etatFinal([
          if (r1 != null) r1,
          if (r2 != null) r2,
        ]);
      } catch (_) {
        e.c1 = const [];
        e.c2 = const [];
        e.etat = EtatSite.inaccessible;
      }

      e.lu = true;
      e.enCours = false;
      e.heure = DateTime.now();
      _prevenir();
    }

    _enCours = false;
  }

  EtatSite _etatFinal(List<ResultatCourse> resultats) {
    if (resultats.isEmpty) return EtatSite.accessibleSansPronostic;
    if (resultats.every((r) => r.etat == EtatSite.inaccessible)) {
      return EtatSite.inaccessible;
    }
    if (resultats.any((r) => r.etat == EtatSite.accessibleAvecPronostic)) {
      return EtatSite.accessibleAvecPronostic;
    }
    return EtatSite.accessibleSansPronostic;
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
