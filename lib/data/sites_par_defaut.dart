import '../models/site.dart';

// Liste de départ, uniquement les sites visibles sur les captures.
// Les sites manquants seront ajoutés avec le bouton +.
final List<Site> sitesParDefaut = [
  // Pronostics basés sur les cotes
  const Site(nom: 'Geny', adresse: 'geny.com/cotes',
      categorie: Categorie.cotes, etat: EtatSite.accessibleAvecPronostic),
  const Site(nom: 'Genybet', adresse: 'https://www.genybet.fr/',
      categorie: Categorie.cotes, etat: EtatSite.accessibleSansPronostic),
  const Site(nom: 'Boturfers Cotes', adresse: 'boturfers.fr/quinte-du-jour/cote',
      categorie: Categorie.cotes, etat: EtatSite.accessibleSansPronostic),
  const Site(nom: 'Le Paddock', adresse: 'le-paddock.fr/cote-pmu',
      categorie: Categorie.cotes, etat: EtatSite.inconnu),
  const Site(nom: 'Turf.bzh', adresse: 'turf.bzh',
      categorie: Categorie.cotes, etat: EtatSite.inaccessible),
  const Site(nom: 'ZEturf', adresse: 'zeturf.fr',
      categorie: Categorie.cotes, etat: EtatSite.accessibleSansPronostic),
  const Site(nom: 'Betclic Turf', adresse: '',
      categorie: Categorie.cotes, etat: EtatSite.accessibleSansPronostic),

  // Pronostics basés sur la musique
  const Site(nom: 'Turf-France', adresse: 'turf-france.com',
      categorie: Categorie.musique, etat: EtatSite.accessibleSansPronostic),
  const Site(nom: 'Equidia', adresse: 'equidia.fr/pronostics/les-notes-equidia',
      categorie: Categorie.musique, etat: EtatSite.accessibleSansPronostic),
  const Site(nom: 'Pronostics-Courses', adresse: 'pronostics-courses.fr',
      categorie: Categorie.musique, etat: EtatSite.accessibleSansPronostic),

  // Synthèse de la presse et des médias
  const Site(nom: 'Tirage-Gagnant', adresse: 'tirage-gagnant.com',
      categorie: Categorie.presse, etat: EtatSite.accessibleSansPronostic),
  const Site(nom: 'Boturfers Presse', adresse: 'boturfers.fr/quinte-du-jour/presse',
      categorie: Categorie.presse, etat: EtatSite.accessibleSansPronostic),
  const Site(nom: 'Pronostics-Turf', adresse: 'pronostics-turf.info',
      categorie: Categorie.presse, etat: EtatSite.accessibleSansPronostic),

  // Pronostics jockeys et entraîneurs
  const Site(nom: 'Zone-Turf', adresse: 'zone-turf.fr',
      categorie: Categorie.jockeys, etat: EtatSite.accessibleSansPronostic),
  const Site(nom: 'CanalTurf', adresse: 'canalturf.com',
      categorie: Categorie.jockeys, etat: EtatSite.accessibleSansPronostic),
  const Site(nom: 'Turfomania', adresse: 'turfomania.fr',
      categorie: Categorie.jockeys, etat: EtatSite.accessibleSansPronostic),
];

// Renvoie les sites d'une catégorie, dans l'ordre de la liste
List<Site> sitesDe(Categorie categorie) {
  return sitesParDefaut.where((s) => s.categorie == categorie).toList();
}
