import 'cible_lonaci.dart';

class LocalisateurUrl {
  static bool estRecherche(String url) => url.contains('html.duckduckgo.com');

  static List<String> candidatsPour(
    String nomSite,
    String adresseBase,
    CibleLonaci cible,
  ) {
    final String base = adresseBase.trim();
    final String domaine = _domaine(base);
    final List<String> urls = [];

    if (domaine.contains('equidia.fr')) {
      urls.add('https://www.equidia.fr/pronostics');
    }

    if (domaine.isNotEmpty) {
      final String ref = 'R${cible.reunion}C${cible.course}';
      final String refLong = 'R${_deux(cible.reunion)}C${_deux(cible.course)}';

      urls.add(_recherche(
        'site:$domaine ("$ref" OR "$refLong") pronostic',
      ));
      urls.add(_recherche(
        'site:$domaine pronostic "${cible.nomPrix}" ${cible.dateLettres}',
      ));
    }

    if (base.isNotEmpty) {
      urls.add(base);
    }

    return urls.toSet().toList();
  }

  static String _recherche(String requete) {
    return 'https://html.duckduckgo.com/html/?q=${Uri.encodeQueryComponent(requete)}';
  }

  static String _deux(int n) => n.toString().padLeft(2, '0');

  static String _domaine(String adresse) {
    if (adresse.isEmpty) return '';
    final String avecSchema =
        adresse.startsWith('http') ? adresse : 'https://$adresse';
    final String hote = (Uri.tryParse(avecSchema)?.host ?? '').toLowerCase();
    return hote.replaceFirst(RegExp(r'^www\.'), '');
  }
}
