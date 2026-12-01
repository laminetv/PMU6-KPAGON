import 'lecteur_page_site.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';

class LecteurZoneTurf implements LecteurPronostic {
  @override
  String get nomSite => 'Zone-Turf';

  @override
  Future<ResultatCourse> lire(InfoCourse course, DateTime date) =>
      verifierPage('https://www.zone-turf.fr/quinte/');
}
