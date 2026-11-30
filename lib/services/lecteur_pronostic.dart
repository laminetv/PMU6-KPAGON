import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/site.dart';
import 'lecteur_site.dart';

// Un cheval avec sa cote
class CoteCheval {
  final int numero;
  final String nom;
  final double cote;

  const CoteCheval({
    required this.numero,
    required this.nom,
    required this.cote,
  });
}

// Résultat d'un site pour une course :
// l'état donne la couleur du cercle (vert, rouge, gris)
// Un site de cotes donne des cotes : on garde les 6 plus petites.
// Un site de pronostics donne directement ses numéros.
class ResultatCourse {
  final EtatSite etat;
  final List<CoteCheval> chevaux;
  final List<int> _liste;

  const ResultatCourse(this.etat, [this.chevaux = const []]) : _liste = const [];

  const ResultatCourse.numeros(this.etat, List<int> numeros)
      : chevaux = const [],
        _liste = numeros;

  // Les 6 numéros du pronostic
  List<int> get numeros {
    if (_liste.isNotEmpty) return _liste.take(6).toList();
    final List<CoteCheval> tri = [...chevaux]
      ..sort((a, b) => a.cote.compareTo(b.cote));
    return tri.take(6).map((c) => c.numero).toList();
  }
}

// Modèle commun : un lecteur par site
abstract class LecteurPronostic {
  // Doit être identique au nom du site dans la liste (ex. Genybet)
  String get nomSite;

  Future<ResultatCourse> lire(InfoCourse course, DateTime date);
}

String deux(int n) => n.toString().padLeft(2, '0');

// Télécharge une page en texte (échoue si le site ne répond pas)
Future<String> telecharger(String adresse) async {
  final http.Response reponse = await http.get(
    Uri.parse(adresse),
    headers: const {
      'User-Agent':
          'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 '
              '(KHTML, like Gecko) Chrome/120.0 Mobile Safari/537.36',
      'Accept-Language': 'fr-FR,fr;q=0.9',
    },
  ).timeout(const Duration(seconds: 20));

  if (reponse.statusCode != 200) {
    throw Exception('Code ${reponse.statusCode}');
  }
  return utf8.decode(reponse.bodyBytes, allowMalformed: true);
}

// Minuscules, sans accents ni ponctuation : pour comparer les noms de prix
String normaliser(String texte) {
  const String avec = 'àâäáãéèêëíìîïóòôöõúùûüçñ';
  const String sans = 'aaaaaeeeeiiiiooooouuuucn';
  final StringBuffer sortie = StringBuffer();
  for (final int r in texte.toLowerCase().runes) {
    final String c = String.fromCharCode(r);
    final int i = avec.indexOf(c);
    sortie.write(i >= 0 ? sans[i] : c);
  }
  return sortie.toString().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}

String _entites(String texte) {
  const Map<String, String> table = {
    '&nbsp;': ' ',
    '&amp;': '&',
    '&eacute;': 'é',
    '&egrave;': 'è',
    '&agrave;': 'à',
    '&ecirc;': 'ê',
    '&ocirc;': 'ô',
    '&icirc;': 'î',
    '&ccedil;': 'ç',
    '&quot;': '"',
    '&apos;': "'",
    '&#039;': "'",
  };
  String resultat = texte;
  table.forEach((k, v) {
    resultat = resultat.replaceAll(k, v);
  });
  return resultat.replaceAllMapped(
    RegExp(r'&#(\d+);'),
    (m) => String.fromCharCode(int.parse(m.group(1)!)),
  );
}

// Enlève les balises HTML et garde le texte
String sansBalises(String html) {
  return _entites(html.replaceAll(RegExp(r'<[^>]*>'), ' '))
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

// Lit un nombre au début du texte : « 2,7 » ou « 7, meilleure cote » donnent 2.7 et 7
double? lireNombre(String texte, {bool exact = false}) {
  final RegExp motif = exact
      ? RegExp(r'^\s*(\d+(?:[.,]\d+)?)\s*$')
      : RegExp(r'^\s*(\d+(?:[.,]\d+)?)');
  final RegExpMatch? m = motif.firstMatch(texte);
  if (m == null) return null;
  return double.tryParse(m.group(1)!.replaceAll(',', '.'));
}

// Découpe toutes les lignes de tableau d'une page : liste de cellules en texte
List<List<String>> lignesTableau(String html) {
  final List<List<String>> lignes = [];
  final RegExp ligne =
      RegExp(r'<tr[^>]*>(.*?)</tr>', caseSensitive: false, dotAll: true);
  final RegExp cellule =
      RegExp(r'<t[dh][^>]*>(.*?)</t[dh]>', caseSensitive: false, dotAll: true);

  for (final RegExpMatch tr in ligne.allMatches(html)) {
    final List<String> cellules = cellule
        .allMatches(tr.group(1)!)
        .map((c) => sansBalises(c.group(1)!))
        .toList();
    if (cellules.isNotEmpty) lignes.add(cellules);
  }
  return lignes;
}
