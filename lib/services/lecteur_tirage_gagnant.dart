import '../models/site.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';

// Lit tirage-gagnant.com : synthèse de la presse pour la course Quinté+ du jour
class LecteurTirageGagnant implements LecteurPronostic {
  @override
  String get nomSite => 'Tirage-Gagnant';

  @override
  Future<ResultatCourse> lire(InfoCourse course, DateTime date) async {
    String page;
    try {
      page = await telecharger('https://tirage-gagnant.com/pronostic-pmu-presse/');
    } catch (_) {
      return const ResultatCourse(EtatSite.inaccessible);
    }

    // Ce site ne couvre que la course Quinté+ : on vérifie que c'est la bonne
    final String texte = sansBalises(page);
    if (course.nom.isEmpty ||
        !normaliser(texte).contains(normaliser(course.nom))) {
      return const ResultatCourse(EtatSite.accessibleSansPronostic);
    }

    final List<int> numeros = _lireTop(texte, page);
    if (numeros.length < 5) {
      return const ResultatCourse(EtatSite.accessibleSansPronostic);
    }
    return ResultatCourse.numeros(EtatSite.accessibleAvecPronostic, numeros);
  }

  // Lit le « TOP 8 PAR POINTS » et garde les 6 premiers numéros
  List<int> _lireTop(String texte, String html) {
    final RegExpMatch? m = RegExp(
      r'(\d{1,2}(?:\s*-\s*\d{1,2}){5,7})\s*TOP\s*8\s*PAR\s*POINTS',
      caseSensitive: false,
    ).firstMatch(texte);
    if (m != null) return _nombres(m.group(1)!);

    // Secours : la description de l'image contient aussi le top 8
    final int i = html.toLowerCase().indexOf('top 8 de la synth');
    if (i >= 0) {
      final int fin = html.length < i + 200 ? html.length : i + 200;
      final RegExpMatch? a =
          RegExp(r'journaux,\s*([\d,\s]+)').firstMatch(html.substring(i, fin));
      if (a != null) return _nombres(a.group(1)!);
    }
    return [];
  }

  List<int> _nombres(String texte) {
    return RegExp(r'\d{1,2}')
        .allMatches(texte)
        .map((m) => int.parse(m.group(0)!))
        .take(6)
        .toList();
  }
}
