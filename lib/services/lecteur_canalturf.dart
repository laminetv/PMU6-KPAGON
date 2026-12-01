import 'lecteur_page_site.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';

class LecteurCanalTurf implements LecteurPronostic {
  @override
  String get nomSite => 'CanalTurf';

  @override
  Future<ResultatCourse> lire(InfoCourse course, DateTime date) =>
      verifierPage('https://www.canalturf.com/');
}
