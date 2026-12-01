import '../models/site.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';

// Lit turf.bzh : l'adresse de la course est construite à partir de la date et de R1C7
// L'adresse de la case n'est pas utilisée pour ce site
class LecteurTurfBzh implements LecteurPronostic {
  @override
  String get nomSite => 'Turf.bzh';

  @override
  Future<ResultatCourse> lire(
      InfoCourse course, DateTime date, String adresse) async {
    if (!RegExp(r'^R\d+C\d+$').hasMatch(course.reference)) {
      return const ResultatCourse(EtatSite.accessibleSansPronostic);
    }

    final String jour = '${deux(date.day)}${deux(date.month)}${date.year}';
    final String url =
        'https://www.turf.bzh/pronostics-pmu-$jour-${course.reference}.html';

    String page;
    try {
      page = await telecharger(url);
    } catch (_) {
      return const ResultatCourse(EtatSite.inaccessible);
    }

    final List<CoteCheval> chevaux = _lireChevaux(page);
    if (chevaux.isEmpty) {
      return const ResultatCourse(EtatSite.accessibleSansPronostic);
    }
    return ResultatCourse(EtatSite.accessibleAvecPronostic, chevaux);
  }

  List<CoteCheval> _lireChevaux(String html) {
    final Map<int, CoteCheval> chevaux = {};

    for (final List<String> c in lignesTableau(html)) {
      if (c.length < 4) continue;
      final int? numero = int.tryParse(c[0]);
      if (numero == null) continue;
      if (normaliser(c.join(' ')).contains('non partant')) continue;

      double? cote;
      for (int i = 2; i < c.length; i++) {
        cote = lireNombre(c[i]);
        if (cote != null) break;
      }
      if (cote == null) continue;

      chevaux[numero] = CoteCheval(numero: numero, nom: c[1], cote: cote);
    }

    final List<CoteCheval> liste = chevaux.values.toList()
      ..sort((a, b) => a.numero.compareTo(b.numero));
    return liste;
  }
}
