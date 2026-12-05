import '../models/site.dart';
import 'cible_lonaci.dart';

class LocalisateurUrl {
  static bool estRecherche(String url) => url.contains('duckduckgo.com');

  static List<String> requetesGoogle(
    String nomSite,
    String adresseBase,
    CibleLonaci cible, {
    Categorie categorie = Categorie.presse,
  }) {
    final String domaine = domaineDe(adresseBase);
    final String ref = 'R${cible.reunion}C${cible.course}';
    final bool estCotes = categorie == Categorie.cotes;
    final List<String> requetes = [];

    if (domaine.isNotEmpty) {
      if (estCotes) {
        requetes.add('site:$domaine $ref ${cible.hippodrome} cotes partants');
        requetes.add('site:$domaine "${cible.nomPrix}" cotes');
      } else {
        requetes.add('site:$domaine $ref pronostic');
        requetes.add('site:$domaine "${cible.nomPrix}" pronostic');
      }
    }
    return requetes;
  }

  static List<String> candidatsDirects(
    String nomSite,
    String adresseBase,
    CibleLonaci cible,
  ) {
    final String base = adresseBase.trim();
    final String domaine = domaineDe(base);
    final List<String> urls = [];

    if (domaine.contains('equidia.fr')) {
      urls.add('https://www.equidia.fr/pronostics');
    } else if (domaine.contains('genybet.fr')) {
      urls.add('https://genybet.fr');
    } else if (domaine.contains('pmu.fr')) {
      urls.add('https://pmu.fr');
    } else if (domaine.contains('zeturf.fr')) {
      urls.add('https://zeturf.fr');
    }

    if (base.isNotEmpty) {
      urls.add(base);
    }
    return urls.toSet().toList();
  }

  static List<String> candidatsSecoursDuckDuckGo(
    String adresseBase,
    CibleLonaci cible, {
    Categorie categorie = Categorie.presse,
  }) {
    final String domaine = domaineDe(adresseBase);
    if (domaine.isEmpty) return const [];
    final String ref = 'R${cible.reunion}C${cible.course}';
    final String mot = categorie == Categorie.cotes ? 'cotes' : 'pronostic';
    final String requete = Uri.encodeQueryComponent('site:$domaine $ref $mot');
    return ['https://html.duckduckgo.com/html/?q=$requete'];
  }

  static String domaineDe(String adresse) {
    final String a = adresse.trim();
    if (a.isEmpty) return '';
    final String avec = a.startsWith('http') ? a : 'https://$a';
    return (Uri.tryParse(avec)?.host ?? '')
        .toLowerCase()
        .replaceFirst(RegExp(r'^www\.'), '');
  }
}
