import 'package:flutter/material.dart';
import '../models/site.dart';
import '../theme/app_theme.dart';

// Ouvre la fenêtre d'ajout (siteExistant == null) ou de modification
Future<void> afficherDialogueSite(
  BuildContext context, {
  Site? siteExistant,
  required Categorie categorie,
  required void Function(Site site) onEnregistrer,
}) {
  final nomCtrl = TextEditingController(text: siteExistant?.nom ?? '');
  final adresseCtrl = TextEditingController(text: siteExistant?.adresse ?? '');

  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.carte,
      title: Text(
        siteExistant == null ? 'Ajouter un site' : 'Modifier le site',
        style: const TextStyle(color: AppColors.texte),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: nomCtrl,
            style: const TextStyle(color: AppColors.texte),
            decoration: _decoration('Nom du site'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: adresseCtrl,
            style: const TextStyle(color: AppColors.texte),
            decoration: _decoration('Adresse du site'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('ANNULER', style: TextStyle(color: AppColors.accent)),
        ),
        TextButton(
          onPressed: () async {
            final nom = nomCtrl.text.trim();
            final adresse = adresseCtrl.text.trim();
            if (nom.isEmpty) return;

            // Demande de confirmation avant l'enregistrement
            final confirme = await showDialog<bool>(
              context: dialogContext,
              builder: (confirmContext) => AlertDialog(
                backgroundColor: AppColors.carte,
                content: const Text(
                  "Confirmer l'enregistrement ?",
                  style: TextStyle(color: AppColors.texte),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(confirmContext, false),
                    child: const Text('NON',
                        style: TextStyle(color: AppColors.accent)),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(confirmContext, true),
                    child: const Text('OUI',
                        style: TextStyle(color: AppColors.accent)),
                  ),
                ],
              ),
            );

            if (confirme != true || !dialogContext.mounted) return;

            onEnregistrer(Site(
              nom: nom,
              adresse: adresse,
              categorie: categorie,
              etat: siteExistant?.etat ?? EtatSite.inconnu,
            ));
            Navigator.pop(dialogContext);
          },
          child: const Text('ENREGISTRER',
              style: TextStyle(color: AppColors.accent)),
        ),
      ],
    ),
  ).whenComplete(() {
    nomCtrl.dispose();
    adresseCtrl.dispose();
  });
}

InputDecoration _decoration(String libelle) {
  return InputDecoration(
    labelText: libelle,
    labelStyle: const TextStyle(color: AppColors.texteSecondaire),
    enabledBorder: const UnderlineInputBorder(
      borderSide: BorderSide(color: AppColors.bordure),
    ),
    focusedBorder: const UnderlineInputBorder(
      borderSide: BorderSide(color: AppColors.accent),
    ),
  );
}
