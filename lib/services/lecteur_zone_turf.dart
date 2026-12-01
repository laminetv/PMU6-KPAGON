import 'chargeur_page.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';

class LecteurZoneTurf implements LecteurPronostic {
  @override
  String get nomSite => 'Zone-Turf';

  @override
  Future<ResultatCourse> lire(
          InfoCourse course, DateTime date, String adresse) async =>
      resultatDePage(await lirePage(adresse, _extraire));

  // À compléter quand la structure de la page est connue
  List<int>? _extraire(String html) => null;
}
