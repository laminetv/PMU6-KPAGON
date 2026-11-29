import 'package:flutter/material.dart';

class AppColors {
  // Fond noir de l'interface
  static const Color fond = Color(0xFF000000);
  // Fond des cartes et des sites
  static const Color carte = Color(0xFF181818);
  // Bordures blanches des zones et des ovales
  static const Color bordure = Color(0xFFFFFFFF);
  // Texte principal
  static const Color texte = Color(0xFFFFFFFF);
  // Texte secondaire (adresses, libellés)
  static const Color texteSecondaire = Color(0xFF9E9E9E);
  // Boutons ANNULER / ENREGISTRER
  static const Color accent = Color(0xFF9C27FF);
  // Traits des bases
  static const Color rouge = Color(0xFFE53935);
  // Pastilles d'état des sites
  static const Color etatVert = Color(0xFF43A047);
  static const Color etatRouge = Color(0xFFE53935);
  static const Color etatGris = Color(0xFF757575);
  static const Color etatBleu = Color(0xFF1E88E5);
}

class AppTheme {
  static ThemeData get sombre {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.fond,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.accent,
        surface: AppColors.carte,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.fond,
        foregroundColor: AppColors.texte,
        elevation: 0,
      ),
      textTheme: const TextTheme(
        titleLarge: TextStyle(
          color: AppColors.texte,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
        bodyMedium: TextStyle(
          color: AppColors.texteSecondaire,
          fontSize: 14,
        ),
      ),
    );
  }
}
