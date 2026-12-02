import 'package:flutter/foundation.dart';
import '../models/affichage_site.dart';
import '../models/site.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';
import 'points_sites.dart';

const int nombreNumeros = 6;

// Nombre de sites lus en parallèle (les navigateurs invisibles restent un par un)
const int lotTaille = 4;

// Numéro de la course en vigueur : la 1re tant qu'elle n'est pas terminée, sinon la 2e
int numeroCourseVigueur(InfosJour i) {
  final InfoCourse? c1 = i.course1;
  final InfoCourse? c2 = i.course2;
  if (c1 != null && !c1.terminee) return 1;
  if (c2 != null) return 2;
  return 1;
}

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
  String _statut = '';

  // Appelé après chaque site lu, pour que la dernière minute se mette à jour tout de suite
  void Function()? surLecture;

  int get total => _etats.length;

  String get statut => _statut;

  EtatSite? etat(String nomSite) => _etats[nomSite]?.etat;

  List<int> _liste(_EtatLecture e, int n) => n == 1 ? e.c1 : e.c2;

  // Nombre de sites qui ont 6 numéros pour la course n
  int complets(int n) =>
      _etats.values.where((e) => _liste(e, n).length >= nombreNumeros).length;

  // Nombre de sites qui citent chaque numéro, pour la course n
  Map<int, int> comptes(int n) {
    final Map<int, int> resultat = {};
    for (final _EtatLecture e in _etats.values) {
      if (_liste(e, n).length < nombreNumeros) continue;
      for (final int num in _liste(e, n)) {
        resultat[num] = (resultat[num] ?? 0) + 1;
      }
    }
    return resultat;
  }

  // Somme des rangs de chaque numéro chez les sites qui le citent (1 = en tête).
  // Plus la somme est petite, plus le numéro est en tête des pronostics.
  Map<int, int> rangs(int n) {
    final Map<int, int> resultat = {};
    for (final _EtatLecture e in _etats.values) {
      final List<int> liste = _liste(e, n);
      if (liste.length < nombreNumeros) continue;
      for (int i = 0; i < liste.length; i++) {
        resultat[liste[i]] = (resultat[liste[i]] ?? 0) + i + 1;
      }
    }
    return resultat;
  }

  // Ordre d'importance : nombre de sites, puis somme des rangs (plus petite = mieux)
  List<int> classement(int n) {
    final Map<int, int> c = comptes(n);
    final Map<int, int> r = rangs(n);
    return c.keys.toList()
      ..sort((a, b) {
        final int parCompte = c[b]!.compareTo(c[a]!);
        if (parCompte != 0) return parCompte;
        final int parRang = (r[a] ?? 0).compareTo(r[b] ?? 0);
        return parRang != 0 ? parRang : a.compareTo(b);
      });
  }

  // Synthèse provisoire affichée dans la fenêtre des sites pendant le passage
  String? syntheseProvisoire(int n) {
    if (complets(n) < 2) return null;
    final List<int> ordre = classement(n);
    return 'Provisoire : ${ordre.take(6).join(' · ')}';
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

  // Jusqu'à 3 tours. Au premier tour, tous les sites sont lus, par lots de 4.
  // Les tours suivants ne reprennent que les sites incomplets, une minute après.
  Future<void> lancer(InfosJour infos) async {
    if (_enCours) return;
    _enCours = true;
    final DateTime date = DateTime.now();
    final int n = numeroCourseVigueur(infos);

    try {
      List<LecteurPronostic> aLire = List.of(lecteurs);
      for (int tour = 1; tour <= 3 && aLire.isNotEmpty && !_arrete; tour++) {
        if (tour > 1) {
          for (int s = 60; s > 0 && !_arrete; s--) {
            _statut =
                'Tour $tour/3 dans $s s · ${complets(n)} sur $total complets';
            _prevenir();
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          if (_arrete) break;
        }

        final List<LecteurPronostic> manquants = [];
        for (int k = 0; k < aLire.length && !_arrete; k += lotTaille) {
          final List<LecteurPronostic> lot =
              aLire.skip(k).take(lotTaille).toList();
          _statut =
              'Tour $tour/3 · ${lot.length} sites en cours · ${complets(n)} sur $total complets';
          _prevenir();
          final List<bool> resultats =
              await Future.wait(lot.map((l) => _lireUn(l, infos, date)));
          for (int j = 0; j < lot.length; j++) {
            if (!resultats[j]) manquants.add(lot[j]);
          }
        }
        aLire = manquants;
      }
    } finally {
      _enCours = false;
    }
    if (!_arrete) {
      _statut = 'Lecture terminée · ${complets(n)} sur $total complets';
      _prevenir();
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
        if (r.numeros.length >= nombreNumeros) {
          e.c1 = r.numeros;
          PointsSites.instance
              .enregistrerProno(c1.reference, l.nomSite, r.numeros);
        } else {
          complet = false;
        }
      }
      if (lire2) {
        final ResultatCourse r = await l.lire(c2, date, adresse);
        resultats.add(r);
        if (r.numeros.length >= nombreNumeros) {
          e.c2 = r.numeros;
          PointsSites.instance
              .enregistrerProno(c2.reference, l.nomSite, r.numeros);
        } else {
          complet = false;
        }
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
    surLecture?.call();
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
