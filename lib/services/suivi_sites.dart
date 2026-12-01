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
// vert = pronostic recueilli, rouge = site accessible sans pronostic.
// Une course terminée n'est plus lue : le dernier pronostic reste affiché.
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
      return AffichageSite(['Pas pu obtenir de résultat'], _heure(e.heure));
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

    try {
      for (final LecteurPronostic l in lecteurs) {
        final _EtatLecture e = _etats[l.nomSite]!;
        final EtatSite avant = e.etat;
        final InfoCourse? c1 = infos.course1;
        final InfoCourse? c2 = infos.course2;
        final bool lire1 = c1 != null && !c1.terminee;
        final bool lire2 = c2 != null && !c2.terminee;

        // Rien à lire (courses terminées) : on garde ce qui est affiché
        if (!lire1 && !lire2) continue;

        e.enCours = true;
        e.etat = EtatSite.inconnu; // bleu
        _prevenir();

        try {
          final List<ResultatCourse> resultats = [];
          if (lire1) {
            final ResultatCourse r = await l.lire(c1, date);
            resultats.add(r);
            e.c1 = r.numeros;
          }
          if (lire2) {
            final ResultatCourse r = await l.lire(c2, date);
            resultats.add(r);
            e.c2 = r.numeros;
          }
          e.etat = _etatFinal(resultats);
        } catch (_) {
          e.etat = avant == EtatSite.inconnu ? EtatSite.inaccessible : avant;
          if (!e.lu) e.etat = EtatSite.inaccessible;
        }

        e.lu = true;
        e.enCours = false;
        e.heure = DateTime.now();
        _prevenir();
      }
    } finally {
      _enCours = false;
    }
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
