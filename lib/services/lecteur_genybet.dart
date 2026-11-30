import '../models/site.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';

// Lit genybet.fr : programme du jour, puis la page de la course (numéros et cotes)
class LecteurGenybet implements LecteurPronostic {
  @override
  String get nomSite => 'Genybet';

  @override
  Future<ResultatCourse> lire(InfoCourse course, DateTime date) async {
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

    String page;
    try {
      page = await telecharger(
          'https://www.genybet.fr/courses/partants-pronostics/$id');
    } catch (_) {
      return const ResultatCourse(EtatSite.inaccessible);
    }

    final List<CoteCheval> chevaux = _lireChevaux(page);
    if (chevaux.isEmpty) {
      return const ResultatCourse(EtatSite.accessibleSansPronostic);
    }
    return ResultatCourse(EtatSite.accessibleAvecPronostic, chevaux);
  }

  // Cherche dans le programme le lien dont le texte est le nom du prix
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

  // Lit le tableau des partants : numéro, nom, cote en direct (ou de référence)
  List<CoteCheval> _lireChevaux(String html) {
    final Map<int, CoteCheval> chevaux = {};

    for (final List<String> c in lignesTableau(html)) {
      if (c.length < 6) continue;
      final int? numero = int.tryParse(c[0]);
      if (numero == null) continue;
      if (normaliser(c.join(' ')).contains('non partant')) continue;

      // La cote est dans l'une des deux dernières cellules (Live puis Réf.)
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
