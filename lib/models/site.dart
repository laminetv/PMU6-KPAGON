import 'package:flutter/material.dart';

// Les 4 catégories, dans l'ordre d'affichage
enum Categorie { cotes, musique, presse, jockeys }

// États du site (à confirmer : sens exact des couleurs)
enum EtatSite { accessibleAvecPronostic, accessibleSansPronostic, inaccessible, inconnu }

extension CategorieAffichage on Categorie {
  String get libelle {
    switch (this) {
      case Categorie.cotes:
        return 'Pronostics basés sur les cotes';
      case Categorie.musique:
        return 'Pronostics basés sur la musique';
      case Categorie.presse:
        return 'Synthèse de la presse et des médias';
      case Categorie.jockeys:
        return 'Pronostics jockeys et entraîneurs';
    }
  }
}

extension EtatAffichage on EtatSite {
  Color get couleur {
    switch (this) {
      case EtatSite.accessibleAvecPronostic:
        return const Color(0xFF43A047); // vert
      case EtatSite.accessibleSansPronostic:
        return const Color(0xFFE53935); // rouge
      case EtatSite.inaccessible:
        return const Color(0xFF757575); // gris
      case EtatSite.inconnu:
        return const Color(0xFF1E88E5); // bleu
    }
  }
}

class Site {
  final String nom;
  final String adresse;
  final Categorie categorie;
  final EtatSite etat;

  const Site({
    required this.nom,
    required this.adresse,
    required this.categorie,
    this.etat = EtatSite.inconnu,
  });

  // Permet de modifier le nom ou l'adresse sans recréer le site à la main
  Site copyWith({String? nom, String? adresse, EtatSite? etat}) {
    return Site(
      nom: nom ?? this.nom,
      adresse: adresse ?? this.adresse,
      categorie: categorie,
      etat: etat ?? this.etat,
    );
  }
}
