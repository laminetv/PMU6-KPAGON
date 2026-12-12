import 'package:flutter/foundation.dart';
import '../models/affichage_site.dart';
import '../models/site.dart';
import 'calendrier_lectures.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';
import 'points_sites.dart';

const int nombreNumeros = 6;

const int nombreNumerosMini = 4;

const int lotTaille = 4;

const int nombreSitesSynthese = 4;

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
  int couches = 0;
  int reponses = 0;
}

class CompteursSite {
  const CompteursSite(this.couches, this.reponses);
  final int couches;
  final int reponses;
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

  void Function()? surLecture;

  int get total => _etats.length;

  String get statut => _statut;

  EtatSite? etat(String nomSite) => _etats[nomSite]?.etat;

  CompteursSite compteursDe(String nomSite) {
    final _EtatLecture? e = _etats[nomSite];
    if (e == null) return const CompteursSite(0, 0);
    return CompteursSite(e.couches, PointsSites.instance.reponses(nomSite));
  }

  List<int> _liste(_EtatLecture e, int n) => n == 1 ? e.c1 : e.c2;

  List<int> _meilleur(List<int> actuel, List<int> nouveau) {
    if (actuel.isEmpty) return nouveau;
    if (nouveau.length > actuel.length) return nouveau;
    if (nouveau.length == actuel.length && !_memesNumeros(actuel, nouveau)) {
      return nouveau;
    }
    return actuel;
  }

  bool _memesNumeros(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  int complets(int n) =>
      _etats.values.where((e) => _liste(e, n).length >= nombreNumeros).length;

  List<MapEntry<String, _EtatLecture>> _participants(int n) {
    final List<MapEntry<String, _EtatLecture>> avecNumeros = _etats.entries
        .where((e) => _liste(e.value, n).length >= nombreNumerosMini)
        .toList();

    List<MapEntry<String, _EtatLecture>> repondus = avecNumeros
        .where((e) => PointsSites.instance.estRetenu(e.key))
        .toList();
    if (repondus.isEmpty) repondus = avecNumeros;

    final Map<String, int> ordre = {
      for (int i = 0; i < lecteurs.length; i++) lecteurs[i].nomSite: i,
    };

    repondus.sort((a, b) {
      final int parPoints = PointsSites.instance
          .points(b.key)
          .compareTo(PointsSites.instance.points(a.key));
      if (parPoints != 0) return parPoints;
      return (ordre[a.key] ?? 0).compareTo(ordre[b.key] ?? 0);
    });

    return repondus.take(nombreSitesSynthese).toList();
  }

  Map<int, int> comptes(int n) {
    final Map<int, int> resultat = {};
    for (final MapEntry<String, _EtatLecture> e in _participants(n)) {
      for (final int num in _liste(e.value, n)) {
        resultat[num] = (resultat[num] ?? 0) + 1;
      }
    }
    return resultat;
  }

  Map<int, int> rangs(int n) {
    final Map<int, int> resultat = {};
    for (final MapEntry<String, _EtatLecture> e in _participants(n)) {
      final List<int> liste = _liste(e.value, n);
      final int m = liste.length < nombreNumeros ? liste.length : nombreNumeros;
      for (int i = 0; i < m; i++) {
        resultat[liste[i]] = (resultat[liste[i]] ?? 0) + i + 1;
      }
    }
    return resultat;
  }

  Map<int, int> scores(int n) {
    final Map<int, int> resultat = {};
    for (final MapEntry<String, _EtatLecture> e in _participants(n)) {
      final List<int> liste = _liste(e.value, n);
      final int m = liste.length < nombreNumeros ? liste.length : nombreNumeros;
      for (int i = 0; i < m; i++) {
        resultat[liste[i]] =
            (resultat[liste[i]] ?? 0) + (nombreNumeros - i);
      }
    }
    return resultat;
  }

  List<int> classement(int n) {
    final Map<int, int> s = scores(n);
    final Map<int, int> c = comptes(n);
    return s.keys.toList()
      ..sort((a, b) {
        final int parScore = s[b]!.compareTo(s[a]!);
        if (parScore != 0) return parScore;
        final int parCompte = c[b]!.compareTo(c[a]!);
        if (parCompte != 0) return parCompte;
        return a.compareTo(b);
      });
  }

  String? syntheseProvisoire(int n) {
    if (_participants(n).isEmpty) return null;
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

  Future<void> _crediterSite(
      String nom, InfosJour infos, DateTime date) async {
    final _EtatLecture? e = _etats[nom];
    if (e == null) return;
    final int nv = numeroCourseVigueur(infos);
    final InfoCourse? cv = nv == 1 ? infos.course1 : infos.course2;
    if (cv == null || cv.terminee) return;
    final DateTime? depart = CalendrierLectures.depart(cv, date);
    if (depart == null) return;
    final DateTime debut = depart.subtract(const Duration(minutes: 60));
    if (date.isBefore(debut) || !date.isBefore(depart)) return;
    final int nb = nv == 1 ? e.c1.length : e.c2.length;
    if (nb < nombreNumerosMini) return;
    await PointsSites.instance.enregistrerConnexion(cv.reference, nom, nb);
  }

  void _restaurerDepuisMemoire(InfosJour infos) {
    final InfoCourse? c1 = infos.course1;
    final InfoCourse? c2 = infos.course2;
    final int n = numeroCourseVigueur(infos);
    for (final LecteurPronostic l in lecteurs) {
      final _EtatLecture e = _etats[l.nomSite]!;
      if (c1 != null && !c1.terminee) {
        final List<int>? p = PointsSites.instance.lectureDu(c1.reference, l.nomSite) ??
            PointsSites.instance.pronoDu(c1.reference, l.nomSite);
        if (p != null) e.c1 = _meilleur(e.c1, p);
      }
      if (c2 != null && !c2.terminee) {
        final List<int>? p = PointsSites.instance.lectureDu(c2.reference, l.nomSite) ??
            PointsSites.instance.pronoDu(c2.reference, l.nomSite);
        if (p != null) e.c2 = _meilleur(e.c2, p);
      }
      if (!e.enCours && _liste(e, n).length >= nombreNumeros) {
        e.etat = EtatSite.accessibleAvecPronostic;
        e.lu = true;
      }
    }
  }

  Future<void> lancer(InfosJour infos) async {
    if (_enCours) return;
    _enCours = true;
    final DateTime date = DateTime.now();
    final int n = numeroCourseVigueur(infos);

    try {
      _restaurerDepuisMemoire(infos);
      for (final LecteurPronostic l in lecteurs) {
        await _crediterSite(l.nomSite, infos, date);
      }
      List<LecteurPronostic> aLire = List.of(lecteurs);
      for (int tour = 1; tour <= 3 && aLire.isNotEmpty && !_arrete; tour++) {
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

  Future<void> relireSeuls(InfosJour infos, Set<String> noms) async {
    final List<LecteurPronostic> cibles =
        lecteurs.where((l) => noms.contains(l.nomSite)).toList();
    if (cibles.isEmpty) return;
    final DateTime date = DateTime.now();
    _restaurerDepuisMemoire(infos);
    await Future.wait(cibles.map((l) => _lireUn(l, infos, date)));
    _prevenir();
  }

  bool _dejaComplet(_EtatLecture e, bool lire1, bool lire2) {
    if (lire1 && e.c1.length < nombreNumeros) return false;
    if (lire2 && e.c2.length < nombreNumeros) return false;
    return true;
  }

  Future<bool> _lireUn(
      LecteurPronostic l, InfosJour infos, DateTime date) async {
    final _EtatLecture e = _etats[l.nomSite]!;
    final InfoCourse? c1 = infos.course1;
    final InfoCourse? c2 = infos.course2;
    final bool lire1 =
        c1 != null && !c1.terminee && e.c1.length < nombreNumeros;
    final bool lire2 =
        c2 != null && !c2.terminee && e.c2.length < nombreNumeros;
    if (!lire1 && !lire2) return true;

    await _crediterSite(l.nomSite, infos, date);

    if (_dejaComplet(e, lire1, lire2)) return true;

    final String adresse = adresseDe(l.nomSite);
    final EtatSite avant = e.etat;
    e.enCours = true;
    e.etat = EtatSite.inconnu;
    _prevenir();

    bool complet = true;
    try {
      final List<ResultatCourse> resultats = [];
      List<int> numerosC1 = e.c1;
      if (lire1) {
        final ResultatCourse r = await l.lire(c1, date, adresse);
        resultats.add(r);
        e.couches++;
        numerosC1 = r.numeros;
        if (r.numeros.length >= nombreNumerosMini) {
          e.c1 = _meilleur(e.c1, r.numeros);
          await PointsSites.instance
              .enregistrerLecture(c1.reference, l.nomSite, e.c1);
        }
        if (r.numeros.length >= nombreNumeros) {
          PointsSites.instance
              .enregistrerProno(c1.reference, l.nomSite, r.numeros);
        } else {
          complet = false;
        }
      }
      if (lire2) {
        final ResultatCourse r = await l.lire(c2, date, adresse);
        resultats.add(r);
        e.couches++;
        if (_memesNumeros(numerosC1, r.numeros)) {
          complet = false;
        } else {
          if (r.numeros.length >= nombreNumerosMini) {
            e.c2 = _meilleur(e.c2, r.numeros);
            await PointsSites.instance
                .enregistrerLecture(c2.reference, l.nomSite, e.c2);
          }
          if (r.numeros.length >= nombreNumeros) {
            PointsSites.instance
                .enregistrerProno(c2.reference, l.nomSite, r.numeros);
          } else {
            complet = false;
          }
        }
      }

      await _crediterSite(l.nomSite, infos, date);

      e.etat = _etatFinal(e, numeroCourseVigueur(infos), resultats);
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

  EtatSite _etatFinal(
      _EtatLecture e, int n, List<ResultatCourse> resultats) {
    if (resultats.isEmpty) return EtatSite.accessibleSansPronostic;
    if (resultats.every((r) => r.etat == EtatSite.inaccessible)) {
      return EtatSite.inaccessible;
    }
    final bool vigueurOk = _liste(e, n).length >= nombreNumeros;
    return vigueurOk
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
