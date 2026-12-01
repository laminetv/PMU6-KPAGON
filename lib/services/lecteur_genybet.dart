import '../models/site.dart';
import 'chargeur_page.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';

// Lit genybet.fr : le programme du jour donne l'identifiant de la course,
// puis la page des partants donne les cotes. Les 6 numéros sont les 6 plus petites cotes.
// L'adresse de la case n'est pas utilisée : ce site a besoin de l'identifiant de la course.
class LecteurGenybet implements LecteurPronostic {
  @override
  String get nomSite => 'Genybet';

  @override
  Future<ResultatCourse> lire(
      InfoCourse course, DateTime date, String adresse) async {
    final String jour = '${deux(date.day)}-${deux(date.month)}-${date.year}';

    String programme;
    try {
      programme = await telecharger('https://www.genybet.fr/reunions/$jour');
    } catch (_) {
      return const ResultatCourse(EtatSite.inaccessible);
    }

    final String? id = _trouverCourse(programme, course.nom);
    if (id == null) {
      return const ResultatCourse(EtatSite.accessibleSansPronostic);
    }

    final PageLue p = await lirePage(
      'https://www.genybet.fr/courses/partants-pronostics/$id',
      (html) => _numeros(_lireChevaux(html)),
    );
    return resultatDePage(p);
  }

  // Les 6 numéros aux plus petites cotes, du plus favori au moins favori
  List<int>? _numeros(List<CoteCheval> chevaux) {
    if (chevaux.isEmpty) return null;
    final List<CoteCheval> tri = [...chevaux]
      ..sort((a, b) => a.cote.compareTo(b.cote));
    return tri.take(6).map((c) => c.numero).toList();
  }

  String? _trouverCourse(String html, String nom) {
    final String cible = normaliser(nom);
    if (cible.isEmpty) return null;

    final RegExp lien = RegExp(
      r'<a[^>]*href="[^"]*courses/partants-pronostics/(\d+)[^"]*"[^>]*>(.*?)</a>',
      caseSensitive: false,
      dotAll: true,
    );
    for (final RegExpMatch m in lien.allMatches(html)) {
      if (normaliser(sansBalises(m.group(2)!)) == cible) {
        return m.group(1);
      }
    }
    return null;
  }

  List<CoteCheval> _lireChevaux(String html) {
    final Map<int, CoteCheval> chevaux = {};

    for (final List<String> c in lignesTableau(html)) {
      if (c.length < 6) continue;
      final int? numero = int.tryParse(c[0]);
      if (numero == null) continue;
      if (normaliser(c.join(' ')).contains('non partant')) continue;

      double? cote;
      for (int i = c.length - 1; i >= c.length - 2; i--) {
        cote = lireNombre(c[i], exact: true);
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
