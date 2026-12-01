import 'lecteur_page_site.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';

class LecteurBoturfers implements LecteurPronostic {
  @override
  String get nomSite => 'Boturfers Presse';

  @override
  Future<ResultatCourse> lire(InfoCourse course, DateTime date) =>
      verifierPage('https://www.boturfers.fr/quinte-du-jour');
}
