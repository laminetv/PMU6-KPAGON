import 'package:flutter/material.dart';
import '../models/affichage_site.dart';
import '../models/site.dart';
import '../theme/app_theme.dart';
import 'carte_site.dart';

class SectionCategorie extends StatelessWidget {
  final String titre;
  final List<Site> sites;
  final VoidCallback onAjouter;
  final void Function(Site site) onEditer;
  final AffichageSite? Function(Site site)? affichageDe;
  // Total de points du site, affiché dans le cercle
  final int Function(Site site)? chiffreDe;

  const SectionCategorie({
    super.key,
    required this.titre,
    required this.sites,
    required this.onAjouter,
    required this.onEditer,
    this.affichageDe,
    this.chiffreDe,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.bordure),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  titre,
                  style: const TextStyle(
                    color: AppColors.texte,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
              GestureDetector(
                onLongPress: onAjouter,
                child: const Icon(
                  Icons.add_circle_outline,
                  color: AppColors.texte,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          for (final site in sites)
            CarteSite(
              site: site,
              onAppuiLong: () => onEditer(site),
              affichage: affichageDe?.call(site),
              chiffre: chiffreDe?.call(site) ?? 0,
            ),
        ],
      ),
    );
  }
}
