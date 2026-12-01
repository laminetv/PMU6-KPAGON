import 'chargeur_page.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';

// Lecteur général : n'importe quel site qui affiche un tableau de partants avec des cotes
class LecteurCotesGenerique implements LecteurPronostic {
  LecteurCotesGenerique(this._nom);

  final String _nom;

  @override
  String get nomSite => _nom;

  @override
  Future<ResultatCourse> lire(
      InfoCourse course, DateTime date, String adresse) async {
    final PageLue p =
        await lirePage(adresse, (html) => extraireCotes(html, course));
    return resultatDePage(p);
  }
}

// Renvoie les 6 numéros aux plus petites cotes, ou null si la page
// ne concerne pas la course lue ou ne contient pas assez de partants
List<int>? extraireCotes(String html, InfoCourse course) {
  final String texte = normaliser(sansBalises(html));
  final String nom = normaliser(course.nom);
  final String ref = course.reference.toLowerCase();

  final bool bonnePage = (nom.isNotEmpty && texte.contains(nom)) ||
      (ref.isNotEmpty && texte.replaceAll(' ', '').contains(ref));
  if (!bonnePage) return null;

  final RegExp decimal = RegExp(r'^\d{1,3}[.,]\d{1,2}$');
  final Map<int, double> cotes = {};

  for (final List<String> c in lignesTableau(html)) {
    if (c.length < 3) continue;
    final int? numero = int.tryParse(c[0].trim());
    if (numero == null || numero < 1 || numero > 30) continue;
    if (normaliser(c.join(' ')).contains('non partant')) continue;

    double? cote;
    for (int i = 1; i < c.length; i++) {
      if (decimal.hasMatch(c[i].trim())) {
        cote = lireNombre(c[i], exact: true);
        break;
      }
    }
    if (cote == null || cote < 1) continue;
    cotes[numero] = cote;
  }

  // Moins de 6 partants cotés : la page n'est pas un tableau de cotes exploitable
  if (cotes.length < 6) return null;

  final List<MapEntry<int, double>> tri = cotes.entries.toList()
    ..sort((a, b) => a.value.compareTo(b.value));
  return tri.take(6).map((e) => e.key).toList();
}
