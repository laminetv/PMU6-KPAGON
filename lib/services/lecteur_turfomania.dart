import 'lecteur_page_site.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';

class LecteurTurfomania implements LecteurPronostic {
  @override
  String get nomSite => 'Turfomania';

  @override
  Future<ResultatCourse> lire(InfoCourse course, DateTime date) =>
      verifierPage('https://www.turfomania.fr/quinte/');
}
