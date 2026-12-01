import 'package:flutter/foundation.dart';
import '../models/affichage_site.dart';
import '../models/site.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';

class _EtatLecture {
  EtatSite etat = EtatSite.inaccessible;
  bool lu = false;
  bool enCours = false;
  List<int> c1 = const [];
  List<int> c2 = const [];
  DateTime? heure;
}

class SuiviSites extends ChangeNotifier {
  SuiviSites(this.lecteurs, this.adresseDe) {
    for (final LecteurPronostic l in lecteurs) {
      _etats[l.nomSite] = _EtatLecture();
    }
  }

  final List<LecteurPronostic> lecteurs;
  // Renvoie l'adresse saisie dans la case du site (ou '' si introuvable)
  final String Function(String nomSite) adresseDe;
  final Map<String, _EtatLecture> _etats = {};
  bool _enCours = false;
  bool _arrete = false;

  EtatSite? etat(String nomSite) => _etats[nomSite]?.etat;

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

        if (!lire1 && !lire2) continue;

        final String adresse = adresseDe(l.nomSite);

        e.enCours = true;
        e.etat = EtatSite.inconnu;
        _prevenir();

        try {
          final List<ResultatCourse> resultats = [];
          if (lire1) {
            final ResultatCourse r = await l.lire(c1, date, adresse);
            resultats.add(r);
            e.c1 = r.numeros;
          }
          if (lire2) {
            final ResultatCourse r = await l.lire(c2, date, adresse);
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
    final bool complet = resultats.any((r) =>
        r.etat == EtatSite.accessibleAvecPronostic && r.numeros.length >= 5);
    return complet
        ? EtatSite.accessibleAvecPronostic
        : EtatSite.accessibleSansPronostic;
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
