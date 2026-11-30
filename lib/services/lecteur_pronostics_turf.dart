import '../models/site.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';

// Lit pronostics-turf.info : « synthèse par points » de la revue de presse
class LecteurPronosticsTurf implements LecteurPronostic {
  @override
  String get nomSite => 'Pronostics-Turf';

  @override
  Future<ResultatCourse> lire(InfoCourse course, DateTime date) async {
    String page;
    try {
      page = await telecharger(
          'https://www.pronostics-turf.info/liste-synthese-de-pronostics-turf.php');
    } catch (_) {
      return const ResultatCourse(EtatSite.inaccessible);
    }

    // Ce site ne couvre que la course Quinté+ : on vérifie que c'est la bonne
    final String texte = sansBalises(page);
    if (course.nom.isEmpty ||
        !normaliser(texte).contains(normaliser(course.nom))) {
      return const ResultatCourse(EtatSite.accessibleSansPronostic);
    }

    final List<int> numeros = _lirePoints(page);
    if (numeros.length < 5) {
      return const ResultatCourse(EtatSite.accessibleSansPronostic);
    }
    return ResultatCourse.numeros(EtatSite.accessibleAvecPronostic, numeros);
  }

  // Le 2e tableau de la page est la synthèse par points : on en prend les 6 premiers
  List<int> _lirePoints(String html) {
    final List<RegExpMatch> images =
        RegExp(r'pronostic-1\.gif').allMatches(html).toList();
    if (images.length < 2) return [];

    final int debutLigne = html.lastIndexOf('<tr', images[1].start);
    final String bloc =
        html.substring(debutLigne < 0 ? images[1].start : debutLigne);

    final List<int> numeros = [];
    for (final List<String> c in lignesTableau(bloc)) {
      if (c.length < 3) continue;
      final int? numero = int.tryParse(c[1]);
      final int? points = int.tryParse(c[2]);
      if (numero == null || points == null) continue;
      if (!numeros.contains(numero)) numeros.add(numero);
      if (numeros.length == 6) break;
    }
    return numeros;
  }
}
