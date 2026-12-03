import 'cible_lonaci.dart';

class LocalisateurUrl {
  static List<String> candidatsPour(
    String nomSite,
    String adresseBase,
    CibleLonaci cible,
  ) {
    final String base = adresseBase.trim();
    final String dom = _domaine(base);
    final List<String> urls = [];

    if (base.isNotEmpty) {
      urls.add(base);
    }

    final String r = 'r${cible.reunion}';
    final String c = 'c${cible.course}';
    final String rc = '${r}${c}';
    final String hippo = cible.hippodromeSlug;

    if (dom.contains('geny.com')) {
      urls.add('https://geny.com{cible.dateIso}?');
      urls.add('https://geny.com{cible.dateIso}-${hippo}-pmu-${rc}');
    } else if (dom.contains('boturfers.fr')) {
      urls.add('https://boturfers.fr');
      urls.add('https://boturfers.fr');
      urls.add('https://boturfers.fr');
    } else if (dom.contains('zeturf.fr')) {
      urls.add('https://zeturf.fr');
    } else if (dom.contains('betclic.fr')) {
      urls.add('https://betclic.fr');
    } else if (dom.contains('le-paddock.fr')) {
      urls.add('https://le-paddock.fr');
    } else if (dom.contains('prono-turf-gratuit.fr')) {
      urls.add('https://prono-turf-gratuit.fr');
    } else if (dom.contains('pronos.org')) {
      urls.add('https://pronos.org');
      urls.add('https://pronos.org');
    } else if (dom.contains('iturf.fr')) {
      urls.add('https://iturf.fr');
    } else if (dom.contains('elite-turf.fr')) {
      urls.add('https://elite-turf.fr');
    } else if (dom.contains('equidia.fr')) {
      urls.add('https://equidia.fr');
    } else if (dom.contains('turf-fr.com')) {
      urls.add('https://turf-fr.com');
      urls.add('https://turf-fr.com');
    } else if (dom.contains('paris-turf.com')) {
      urls.add('https://paris-turf.com');
      urls.add('https://paris-turf.com');
    } else if (dom.contains('zone-turf.fr')) {
      urls.add('https://zone-turf.fr');
      urls.add('https://zone-turf.fr');
    } else if (dom.contains('canalturf.com')) {
      urls.add('https://canalturf.com');
      urls.add('https://canalturf.com');
    } else if (dom.contains('turfomania.fr')) {
      urls.add('https://turfomania.fr');
      urls.add('https://turfomania.fr');
    } else if (dom.contains('pmu.fr')) {
      urls.add('https://pmu.fr');
    } else if (dom.contains('turfoo.fr')) {
      urls.add('https://turfoo.fr');
      urls.add('https://turfoo.fr');
    } else if (dom.contains('statoprono.com')) {
      urls.add('http://statoprono.com');
    }

    final String requete = Uri.encodeComponent(
      'pronostic $nomSite ${cible.hippodrome} ${cible.reference} ${cible.dateFr}',
    );
    urls.add('https://duckduckgo.com');

    return urls.toSet().toList();
  }

  static String _domaine(String url) {
    try {
      return Uri.parse(url).host.toLowerCase();
    } catch (_) {
      return url.toLowerCase();
    }
  }
}
