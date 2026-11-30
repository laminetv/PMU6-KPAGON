import '../models/site.dart';

// Liste de départ des sites (25 sites).
// D'autres sites peuvent être ajoutés avec le bouton +.
final List<Site> sitesParDefaut = [
  // Catégorie 1 : cotes en temps réel
  const Site(nom: 'Geny', adresse: 'geny.com/cotes',
      categorie: Categorie.cotes, etat: EtatSite.accessibleAvecPronostic),
  const Site(nom: 'Genybet', adresse: 'genybet.fr',
      categorie: Categorie.cotes, etat: EtatSite.accessibleSansPronostic),
  const Site(nom: 'Boturfers Cotes', adresse: 'boturfers.fr/quinte-du-jour/cote',
      categorie: Categorie.cotes, etat: EtatSite.accessibleSansPronostic),
  const Site(nom: 'Le Paddock', adresse: 'le-paddock.fr/cote-pmu',
      categorie: Categorie.cotes, etat: EtatSite.inconnu),
  const Site(nom: 'Turf.bzh', adresse: 'turf.bzh',
      categorie: Categorie.cotes, etat: EtatSite.inaccessible),
  const Site(nom: 'ZEturf', adresse: 'zeturf.fr',
      categorie: Categorie.cotes, etat: EtatSite.accessibleSansPronostic),
  const Site(nom: 'Betclic Turf', adresse: 'betclic.fr',
      categorie: Categorie.cotes, etat: EtatSite.accessibleSansPronostic),

  // Catégorie 2 : synthèse de la presse et des médias
  const Site(nom: 'Tirage-Gagnant', adresse: 'tirage-gagnant.com',
      categorie: Categorie.presse, etat: EtatSite.accessibleSansPronostic),
  const Site(nom: 'Boturfers Presse', adresse: 'boturfers.fr/quinte-du-jour/presse',
      categorie: Categorie.presse, etat: EtatSite.accessibleSansPronostic),
  const Site(nom: 'Pronostics-Turf', adresse: 'pronostics-turf.info',
      categorie: Categorie.presse, etat: EtatSite.accessibleSansPronostic),
  const Site(nom: 'Statoprono', adresse: 'statoprono.com',
      categorie: Categorie.presse, etat: EtatSite.inconnu),
  const Site(nom: 'Prono-Turf-Gratuit', adresse: 'prono-turf-gratuit.fr',
      categorie: Categorie.presse, etat: EtatSite.inconnu),
  const Site(nom: 'Pronos.org', adresse: 'pronos.org',
      categorie: Categorie.presse, etat: EtatSite.inconnu),
  const Site(nom: 'iTurf', adresse: 'iturf.fr',
      categorie: Categorie.presse, etat: EtatSite.inconnu),
  const Site(nom: "Elite Turf Côte d'Ivoire", adresse: 'elite-turf.fr',
      categorie: Categorie.presse, etat: EtatSite.inconnu),

  // Catégorie 3 : musique et statistiques
  const Site(nom: 'Turf-France', adresse: 'turf-france.com',
      categorie: Categorie.musique, etat: EtatSite.accessibleSansPronostic),
  const Site(nom: 'Equidia', adresse: 'equidia.fr/pronostics/les-notes-equidia',
      categorie: Categorie.musique, etat: EtatSite.accessibleSansPronostic),
  const Site(nom: 'Pronostics-Courses', adresse: 'pronostics-courses.fr',
      categorie: Categorie.musique, etat: EtatSite.accessibleSansPronostic),
  const Site(nom: 'Turf.fr', adresse: 'turf.fr',
      categorie: Categorie.musique, etat: EtatSite.inconnu),
  const Site(nom: 'Paris-Turf', adresse: 'paris-turf.com',
      categorie: Categorie.musique, etat: EtatSite.inconnu),

  // Catégorie 4 : stats jockeys / entraîneurs et direct
  const Site(nom: 'Zone-Turf', adresse: 'zone-turf.fr',
      categorie: Categorie.jockeys, etat: EtatSite.accessibleSansPronostic),
  const Site(nom: 'CanalTurf', adresse: 'canalturf.com',
      categorie: Categorie.jockeys, etat: EtatSite.accessibleSansPronostic),
  const Site(nom: 'Turfomania', adresse: 'turfomania.fr',
      categorie: Categorie.jockeys, etat: EtatSite.accessibleSansPronostic),
  const Site(nom: 'PMU.fr', adresse: 'pmu.fr',
      categorie: Categorie.jockeys, etat: EtatSite.inconnu),
  const Site(nom: 'Turfoo', adresse: 'turfoo.fr',
      categorie: Categorie.jockeys, etat: EtatSite.inconnu),
];

// Renvoie les sites d'une catégorie, dans l'ordre de la liste
List<Site> sitesDe(Categorie categorie) {
  return sitesParDefaut.where((s) => s.categorie == categorie).toList();
}
