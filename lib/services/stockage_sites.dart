import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/sites_par_defaut.dart';
import '../models/site.dart';

class StockageSites {
  static const String _cle = 'sites_v2';

  static Future<List<Site>> charger() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? brut = prefs.getString(_cle);
    if (brut == null) return List.of(sitesParDefaut);
    try {
      final List<dynamic> liste = jsonDecode(brut) as List<dynamic>;
      return liste.map((e) {
        final Map<String, dynamic> m = e as Map<String, dynamic>;
        return Site(
          nom: m['nom'] as String,
          adresse: m['adresse'] as String,
          categorie: Categorie.values[m['categorie'] as int],
          etat: EtatSite.inaccessible,
        );
      }).toList();
    } catch (_) {
      return List.of(sitesParDefaut);
    }
  }

  static Future<void> enregistrer(List<Site> sites) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final List<Map<String, Object>> liste = sites
        .map((s) => <String, Object>{
              'nom': s.nom,
              'adresse': s.adresse,
              'categorie': s.categorie.index,
            })
        .toList();
    await prefs.setString(_cle, jsonEncode(liste));
  }
}
