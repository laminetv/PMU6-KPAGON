import 'chargeur_page.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';

// Lit la synthèse de la presse (TOP 8 PAR POINTS) à l'adresse de la case
class LecteurTirageGagnant implements LecteurPronostic {
  @override
  String get nomSite => 'Tirage-Gagnant';

  @override
  Future<ResultatCourse> lire(
      InfoCourse course, DateTime date, String adresse) async {
    final PageLue p =
        await lirePage(adresse, (html) => _extraire(html, course.nom));
    return resultatDePage(p);
  }

  // Ce site ne couvre que la course Quinté+ : on vérifie que c'est la bonne
  List<int>? _extraire(String html, String nom) {
    final String texte = sansBalises(html);
    if (nom.isEmpty || !normaliser(texte).contains(normaliser(nom))) {
      return null;
    }
    return _lireTop(texte, html);
  }

  List<int> _lireTop(String texte, String html) {
    final RegExpMatch? m = RegExp(
      r'(\d{1,2}(?:\s*-\s*\d{1,2}){5,7})\s*TOP\s*8\s*PAR\s*POINTS',
      caseSensitive: false,
    ).firstMatch(texte);
    if (m != null) return _nombres(m.group(1)!);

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
