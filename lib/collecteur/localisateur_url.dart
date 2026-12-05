import '../models/site.dart';
import 'cible_lonaci.dart';

class LocalisateurUrl {
  static bool estRecherche(String url) => url.contains('duckduckgo.com');

  static List<String> candidatsPour(
    String nomSite,
    String adresseBase,
    CibleLonaci cible, {
    Categorie categorie = Categorie.presse,
  }) {
    final String base = adresseBase.trim();
    final String domaine = _domaine(base);
    final List<String> urls = [];

    final String ref = 'R${cible.reunion}C${cible.course}';
    final String refLong = 'R${_deux(cible.reunion)}C${_deux(cible.course)}';
    final bool estCotes = categorie == Categorie.cotes;

    // 1. Accès directs connus pour accélérer les sites majeurs
    if (domaine.contains('equidia.fr')) {
      urls.add(
        'https://equidia.fr{_dateIso(cible)}/R${cible.reunion}/C${cible.course}',
      );
      urls.add('https://equidia.fr');
    } else if (domaine.contains('genybet.fr')) {
      urls.add('https://genybet.fr');
    } else if (domaine.contains('pmu.fr')) {
      urls.add('https://pmu.fr');
    } else if (domaine.contains('zeturf.fr')) {
      urls.add('https://zeturf.fr');
    }

    // 2. Requêtes de recherche simples (sans parenthèses ni OR pour DuckDuckGo HTML)
    if (domaine.isNotEmpty) {
      if (estCotes) {
        urls.add(_recherche('site:$domaine $ref ${cible.hippodrome} cotes'));
        urls.add(_recherche('site:$domaine "${cible.nomPrix}" partants cotes'));
        urls.add(_recherche('site:$domaine $refLong pronostic'));
      } else {
        urls.add(_recherche('site:$domaine $ref pronostic'));
        urls.add(_recherche('site:$domaine "${cible.nomPrix}" pronostic'));
        if (cible.reunion == 1) {
          urls.add(_recherche('site:$domaine quinte ${cible.hippodrome} pronostic'));
        }
      }
    }

    // 3. Page d'accueil en dernier recours
    if (base.isNotEmpty) {
      urls.add(base);
    }

    return urls.toSet().toList();
  }

  static String _recherche(String requete) {
    return 'https://duckduckgo.com{Uri.encodeQueryComponent(requete)}';
  }

  static String _dateIso(CibleLonaci cible) {
    final DateTime d = cible.date;
    return '${d.year}-${_deux(d.month)}-${_deux(d.day)}';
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
