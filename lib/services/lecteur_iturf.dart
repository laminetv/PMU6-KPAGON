import 'lecteur_page_site.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';

class LecteurIturf implements LecteurPronostic {
  @override
  String get nomSite => 'iTurf';

  @override
  Future<ResultatCourse> lire(InfoCourse course, DateTime date) =>
      verifierPage('https://www.iturf.fr/quinte/quinte-du-jour.php');
}
