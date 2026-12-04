import 'cible_lonaci.dart';

class LocalisateurUrl {
  static List<String> candidatsPour(
    String nomSite,
    String adresseBase,
    CibleLonaci cible,
  ) {
    final String base = adresseBase.trim();
    final String dom = _domaine(base);
    final String domPropre = dom.replaceFirst(RegExp(r'^www\.'), '');
    final List<String> urls = [];

    final String r = 'r${cible.reunion}';
    final String c = 'c${cible.course}';
    final String rc = '$r$c';
    final String hippo = cible.hippodromeSlug;
    final String prix = cible.nomPrixSlug;

    // 1. URLs directes vers les pages pronostics / quinté de chaque site
    if (domPropre.contains('geny.com')) {
      urls.add('https://geny.com{cible.dateIso}-$hippo-pmu-$prix');
      urls.add('https://geny.com');
    } else if (domPropre.contains('boturfers.fr')) {
      urls.add('https://boturfers.fr');
      urls.add('https://boturfers.fr');
    } else if (domPropre.contains('zeturf.fr')) {
      urls.add('https://zeturf.fr');
    } else if (domPropre.contains('canalturf.com')) {
      urls.add('https://canalturf.com{cible.dateIso}/$hippo/$prix');
      urls.add('https://canalturf.com');
    } else if (domPropre.contains('zone-turf.fr')) {
      urls.add('https://zone-turf.fr');
      urls.add('https://zone-turf.fr');
    } else if (domPropre.contains('turfomania.fr')) {
      urls.add('https://turfomania.fr');
      urls.add('https://turfomania.fr');
    } else if (domPropre.contains('turfoo.fr')) {
      urls.add('https://turfoo.fr');
    } else if (domPropre.contains('equidia.fr')) {
      urls.add('https://equidia.fr');
      urls.add('https://equidia.fr');
    } else if (domPropre.contains('paris-turf.com')) {
      urls.add('https://paris-turf.com');
    } else if (domPropre.contains('turf-fr.com')) {
      urls.add('https://turf-fr.com');
    } else if (domPropre.contains('pronos.org')) {
      urls.add('https://pronos.org');
    } else if (domPropre.contains('prono-turf-gratuit.fr')) {
      urls.add('https://prono-turf-gratuit.fr');
    } else if (domPropre.contains('iturf.fr')) {
      urls.add('https://iturf.fr');
    } else if (domPropre.contains('tirage-gagnant.com')) {
      urls.add('https://tirage-gagnant.com');
    }

    // 2. Recherche ciblée sur le domaine avec les références LONACI (Prix + Hippodrome + Date)
    if (domPropre.isNotEmpty) {
      final String reqPrix = Uri.encodeComponent(
        'site:$domPropre pronostic "${cible.nomPrix}" ${cible.hippodrome} ${cible.dateLettres}',
      );
      urls.add('https://duckduckgo.com');

      final String reqQuinte = Uri.encodeComponent(
        'site:$domPropre pronostic quinté ${cible.nomPrix} ${cible.dateLettres}',
      );
      urls.add('https://duckduckgo.com');
    }

    // 3. Fallback sur l'adresse de base si fournie
    if (base.isNotEmpty) {
      urls.add(base);
    }

    return urls.toSet().toList();
  }

  static String _domaine(String url) {
    try {
      final String avecSchema = url.startsWith('http') ? url : 'https://$url';
      return Uri.parse(avecSchema).host.toLowerCase();
    } catch (_) {
      return url.toLowerCase();
    }
  }
}
