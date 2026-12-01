import 'chargeur_page.dart';
import 'lecteur_pronostic.dart';
import 'lecteur_site.dart';

class LecteurBoturfers implements LecteurPronostic {
  @override
  String get nomSite => 'Boturfers Presse';

  @override
  Future<ResultatCourse> lire(
          InfoCourse course, DateTime date, String adresse) async =>
      resultatDePage(await lirePage(adresse, _extraire));

  // À compléter quand la structure de la page est connue
  List<int>? _extraire(String html) => null;
}
