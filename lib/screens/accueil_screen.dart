import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/sites_par_defaut.dart';
import '../models/site.dart';
import '../theme/app_theme.dart';
import '../widgets/dialogue_site.dart';
import '../widgets/section_categorie.dart';

class AccueilScreen extends StatefulWidget {
  const AccueilScreen({super.key});

  @override
  State<AccueilScreen> createState() => _AccueilScreenState();
}

class _AccueilScreenState extends State<AccueilScreen> {
  bool _fenetreOuverte = false;
  late List<Site> _sites;

  @override
  void initState() {
    super.initState();
    _sites = List.of(sitesParDefaut);
  }

  void _ouvrirFenetre() {
    if (!_fenetreOuverte) setState(() => _fenetreOuverte = true);
  }

  void _fermerFenetre() {
    if (_fenetreOuverte) setState(() => _fenetreOuverte = false);
  }

  void _rafraichir() {
    // La vraie actualisation des données sera ajoutée plus tard
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Actualisé'),
        duration: Duration(seconds: 1),
      ),
    );
  }

  List<Site> _sitesDe(Categorie categorie) {
    return _sites.where((s) => s.categorie == categorie).toList();
  }

  void _ajouterSite(Categorie categorie) {
    afficherDialogueSite(
      context,
      categorie: categorie,
      onEnregistrer: (site) => setState(() => _sites.add(site)),
    );
  }

  void _editerSite(Site ancien) {
    afficherDialogueSite(
      context,
      siteExistant: ancien,
      categorie: ancien.categorie,
      onEnregistrer: (nouveau) => setState(() {
        final i = _sites.indexOf(ancien);
        if (i >= 0) _sites[i] = nouveau;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_fenetreOuverte,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _fermerFenetre();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Color(0xFF000000),
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: Color(0xFF000000),
          systemNavigationBarIconBrightness: Brightness.light,
        ),
        // Empêche l'agrandissement de la police du téléphone de faire
        // déborder les zones (bandes jaunes et noires)
        child: MediaQuery.withClampedTextScaling(
          minScaleFactor: 1.0,
          maxScaleFactor: 1.0,
          child: Scaffold(
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Zone 1 : la date, une seule ligne
                    _zone(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      enfant: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'dimanche 29 novembre 2026',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.texte,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const Text(
                            'V1.0',
                            style: TextStyle(
                              color: AppColors.texteSecondaire,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Zone 2 : 1re course, flèche (appui long = ouvrir, appui bref = fermer)
                    _zone(
                      hauteur: 92,
                      enfant: Stack(
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(right: 36),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('1re course : heure, hippodrome, distance',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: AppColors.texte, fontSize: 13)),
                                Text('Ligne 2 à compléter',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: AppColors.texteSecondaire,
                                        fontSize: 13)),
                                Text('Ligne 3 à compléter',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: AppColors.texteSecondaire,
                                        fontSize: 13)),
                              ],
                            ),
                          ),
                          Positioned(
                            top: 0,
                            right: 0,
                            child: GestureDetector(
                              onTap: _fermerFenetre,
                              onLongPress: _ouvrirFenetre,
                              child: Icon(
                                _fenetreOuverte
                                    ? Icons.keyboard_arrow_up
                                    : Icons.keyboard_arrow_down,
                                color: AppColors.texte,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Zone 3 : 2e course, rafraîchissement (appui long)
                    _zone(
                      hauteur: 92,
                      enfant: Stack(
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(right: 36),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('2e course : heure, hippodrome, distance',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: AppColors.texte, fontSize: 13)),
                                Text('Ligne 2 à compléter',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: AppColors.texteSecondaire,
                                        fontSize: 13)),
                                Text('Ligne 3 à compléter',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: AppColors.texteSecondaire,
                                        fontSize: 13)),
                              ],
                            ),
                          ),
                          Positioned(
                            top: 0,
                            right: 0,
                            child: GestureDetector(
                              onLongPress: _rafraichir,
                              child: const Icon(Icons.refresh,
                                  color: AppColors.texte),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Zone 4 : dernière minute, 2 lignes
                    _zone(
                      hauteur: 64,
                      enfant: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Dernière minute : partants, forfaits',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: AppColors.texte, fontSize: 13)),
                          Text('Ligne 2 à compléter',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: AppColors.texteSecondaire,
                                  fontSize: 13)),
                        ],
                      ),
                    ),

                    // Contenu : fenêtre des sites OU grille H1 à H4
                    Expanded(
                      child: _fenetreOuverte ? _vueSites() : _vueGrille(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _vueSites() {
    return ListView(
      children: [
        SectionCategorie(
          titre: 'COTES EN TEMPS RÉEL',
          sites: _sitesDe(Categorie.cotes),
          onAjouter: () => _ajouterSite(Categorie.cotes),
          onEditer: _editerSite,
        ),
        SectionCategorie(
          titre: 'MUSIQUE ET STATISTIQUES',
          sites: _sitesDe(Categorie.musique),
          onAjouter: () => _ajouterSite(Categorie.musique),
          onEditer: _editerSite,
        ),
        SectionCategorie(
          titre: 'SYNTHÈSE DE LA PRESSE',
          sites: _sitesDe(Categorie.presse),
          onAjouter: () => _ajouterSite(Categorie.presse),
          onEditer: _editerSite,
        ),
        SectionCategorie(
          titre: 'STATS JOCKEYS / ENTRAÎNEURS & ARRIVÉES EN DIRECT',
          sites: _sitesDe(Categorie.jockeys),
          onAjouter: () => _ajouterSite(Categorie.jockeys),
          onEditer: _editerSite,
        ),
      ],
    );
  }

  Widget _vueGrille() {
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _ligne(groupes: const [1, 2, 3], base: true, bouton: null),
        _ligne(groupes: const [1, 2, 3], base: true, bouton: 'H1'),
        _ligne(groupes: const [3, 3], base: false, bouton: 'H2'),
        _ligne(groupes: const [3, 3], base: false, bouton: 'H3'),
        _ligne(groupes: const [3, 3], base: false, bouton: 'H4'),
      ],
    );
  }
}

Widget _zone({
  double? hauteur,
  required Widget enfant,
  EdgeInsets padding = const EdgeInsets.all(10),
}) {
  return Container(
    height: hauteur,
    margin: const EdgeInsets.only(bottom: 8),
    padding: padding,
    decoration: BoxDecoration(
      border: Border.all(color: AppColors.bordure),
      borderRadius: BorderRadius.circular(8),
    ),
    child: enfant,
  );
}

Widget _ligne({
  required List<int> groupes,
  required bool base,
  String? bouton,
}) {
  return Container(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Expanded(
          child: Row(
            children: [
              for (int i = 0; i < groupes.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                _groupe(groupes[i], base: base),
              ],
            ],
          ),
        ),
        const Icon(Icons.arrow_forward, size: 16, color: AppColors.texte),
        const SizedBox(width: 4),
        SizedBox(
          width: 56,
          child: Center(
            child: bouton != null
                ? _boutonRond(bouton)
                : const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('DERNIÈRE',
                          style: TextStyle(
                              color: AppColors.texte,
                              fontSize: 9,
                              fontWeight: FontWeight.bold)),
                      Text('MINUTE',
                          style: TextStyle(
                              color: AppColors.texte,
                              fontSize: 9,
                              fontWeight: FontWeight.bold)),
                    ],
                  ),
          ),
        ),
      ],
    ),
  );
}

Widget _groupe(int n, {required bool base}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(
          n,
          (_) => Container(
            margin: const EdgeInsets.only(right: 3),
            width: 30,
            height: 46,
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.bordure),
              borderRadius: BorderRadius.circular(15),
            ),
          ),
        ),
      ),
      if (base) ...[
        const SizedBox(height: 4),
        Container(width: n * 33.0 - 3, height: 2, color: AppColors.rouge),
        const Text(
          'BASE',
          style: TextStyle(
              color: AppColors.texte,
              fontSize: 10,
              fontWeight: FontWeight.bold),
        ),
      ],
    ],
  );
}

Widget _boutonRond(String texte) {
  return Container(
    width: 50,
    height: 50,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: const Color(0xFF333333),
      border: Border.all(color: AppColors.bordure),
    ),
    child: Text(
      texte,
      style: const TextStyle(
          color: AppColors.texte,
          fontWeight: FontWeight.bold,
          fontSize: 16),
    ),
  );
}
