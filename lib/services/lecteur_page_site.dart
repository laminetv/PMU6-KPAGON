import '../models/site.dart';
import 'lecteur_pronostic.dart';

Future<ResultatCourse> verifierPage(String adresse) async {
  try {
    await telecharger(adresse);
  } catch (_) {
    return const ResultatCourse(EtatSite.inaccessible);
  }
  return const ResultatCourse(EtatSite.accessibleSansPronostic);
}
