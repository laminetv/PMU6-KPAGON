import 'lecteur_page_site.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';

class LecteurTurfoo implements LecteurPronostic {
  @override
  String get nomSite => 'Turfoo';

  @override
  Future<ResultatCourse> lire(InfoCourse course, DateTime date) =>
      verifierPage('https://www.turfoo.fr/pronostics-pmu/tierce/');
}
