import 'chargeur_page.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';

// Lit la « synthèse par points » de la revue de presse à l'adresse de la case
class LecteurPronosticsTurf implements LecteurPronostic {
  @override
  String get nomSite => 'Pronostics-Turf';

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
    return _lirePoints(html);
  }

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
