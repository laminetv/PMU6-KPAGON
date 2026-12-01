import 'package:flutter/foundation.dart';
import '../models/affichage_site.dart';
import '../models/site.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';

const int nombreNumeros = 6;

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
  final String Function(String nomSite) adresseDe;
  final Map<String, _EtatLecture> _etats = {};
  bool _enCours = false;
  bool _arrete = false;

  int get total => _etats.length;

  int get nombreLus => _etats.values.where((e) => e.lu).length;

  EtatSite? etat(String nomSite) => _etats[nomSite]?.etat;

  // Nombre de sites qui citent chaque numéro (Nationale 1)
  Map<int, int> comptes1() {
    final Map<int, int> comptes = {};
    for (final _EtatLecture e in _etats.values) {
      for (final int n in e.c1) {
        comptes[n] = (comptes[n] ?? 0) + 1;
      }
    }
    return comptes;
  }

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

  // Une période : jusqu'à 3 tours. Au premier tour, tous les sites sont lus.
  // Les tours suivants ne reprennent que les sites incomplets, une minute après.
  Future<void> lancer(InfosJour infos) async {
    if (_enCours) return;
    _enCours = true;
    final DateTime date = DateTime.now();

    try {
      List<LecteurPronostic> aLire = List.of(lecteurs);
      for (int tour = 1; tour <= 3 && aLire.isNotEmpty && !_arrete; tour++) {
        if (tour > 1) {
          await Future<void>.delayed(const Duration(minutes: 1));
          if (_arrete) break;
        }
        final List<LecteurPronostic> manquants = [];
        for (final LecteurPronostic l in aLire) {
          if (_arrete) break;
          final bool complet = await _lireUn(l, infos, date);
          if (!complet) manquants.add(l);
        }
        aLire = manquants;
      }
    } finally {
      _enCours = false;
    }
  }

  // Lit un site pour les courses non terminées.
  // Renvoie true si toutes les courses lues ont 6 numéros.
  Future<bool> _lireUn(
      LecteurPronostic l, InfosJour infos, DateTime date) async {
    final _EtatLecture e = _etats[l.nomSite]!;
    final InfoCourse? c1 = infos.course1;
    final InfoCourse? c2 = infos.course2;
    final bool lire1 = c1 != null && !c1.terminee;
    final bool lire2 = c2 != null && !c2.terminee;
    if (!lire1 && !lire2) return true;

    final String adresse = adresseDe(l.nomSite);
    final EtatSite avant = e.etat;
    e.enCours = true;
    e.etat = EtatSite.inconnu;
    _prevenir();

    bool complet = true;
    try {
      final List<ResultatCourse> resultats = [];
      if (lire1) {
        final ResultatCourse r = await l.lire(c1, date, adresse);
        resultats.add(r);
        // Un résultat incomplet ne remplace pas le dernier résultat complet
        if (r.numeros.length >= nombreNumeros) e.c1 = r.numeros;
        if (r.numeros.length < nombreNumeros) complet = false;
      }
      if (lire2) {
        final ResultatCourse r = await l.lire(c2, date, adresse);
        resultats.add(r);
        if (r.numeros.length >= nombreNumeros) e.c2 = r.numeros;
        if (r.numeros.length < nombreNumeros) complet = false;
      }
      e.etat = _etatFinal(resultats);
      if (resultats.any((r) => r.etat != EtatSite.inaccessible)) {
        e.heure = DateTime.now();
      }
    } catch (_) {
      e.etat = avant == EtatSite.inconnu ? EtatSite.inaccessible : avant;
      complet = false;
    }

    e.lu = true;
    e.enCours = false;
    _prevenir();
    return complet;
  }

  EtatSite _etatFinal(List<ResultatCourse> resultats) {
    if (resultats.isEmpty) return EtatSite.accessibleSansPronostic;
    if (resultats.every((r) => r.etat == EtatSite.inaccessible)) {
      return EtatSite.inaccessible;
    }
    final bool complet =
        resultats.any((r) => r.numeros.length >= nombreNumeros);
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
