import '../services/lecteur_pronostic.dart';
import 'cible_lonaci.dart';

class ExtracteurIntelligent {
  static List<int> extraire(
    String textePage,
    String htmlPage,
    CibleLonaci cible, {
    required bool modeCotes,
  }) {
    if (textePage.trim().isEmpty && htmlPage.trim().isEmpty) return const [];

    if (!_correspondCourse(textePage, cible)) {
      return const [];
    }

    if (modeCotes) {
      final List<int> parCotes = _extraireParCotes(htmlPage, cible);
      if (parCotes.length >= 6) return parCotes.take(6).toList();
    }

    final List<int> parProno = _extraireSuitePronostic(textePage, cible);
    if (parProno.length >= 6) return parProno.take(6).toList();

    if (!modeCotes) {
      final List<int> secoursCotes = _extraireParCotes(htmlPage, cible);
      if (secoursCotes.length >= 6) return secoursCotes.take(6).toList();
    }

    return const [];
  }

  static bool _correspondCourse(String texte, CibleLonaci cible) {
    final String norm = normaliser(texte);
    final String ref = cible.reference.toLowerCase();
    final String rcLong = 'reunion ${cible.reunion} course ${cible.course}';
    final String hippo = normaliser(cible.hippodrome);
    final String prix = normaliser(cible.nomPrix);

    final bool aRef = norm.replaceAll(' ', '').contains(ref) ||
        norm.contains(rcLong);
    final bool aHippo = hippo.length >= 4 && norm.contains(hippo);
    final bool aPrix = prix.length >= 6 && norm.contains(prix);

    if (aPrix) return true;
    if (aRef && aHippo) return true;
    if (cible.reunion == 1 && cible.course == 1 && aHippo && norm.contains('quinte')) {
      return true;
    }
    return aRef || aHippo;
  }

  static List<int> _extraireParCotes(String html, CibleLonaci cible) {
    final RegExp decimal = RegExp(r'^\d{1,3}[.,]\d{1,2}$');
    final Map<int, double> cotes = {};

    for (final List<String> ligne in lignesTableau(html)) {
      if (ligne.length < 3) continue;
      final int? num = int.tryParse(ligne[0].trim());
      if (!_numeroValide(num, cible)) continue;
      if (normaliser(ligne.join(' ')).contains('non partant')) continue;

      double? coteTrouvee;
      for (int i = 1; i < ligne.length; i++) {
        final String cell = ligne[i].trim();
        if (decimal.hasMatch(cell)) {
          final double? val = lireNombre(cell, exact: true);
          if (val != null && val >= 1.0 && val < 500.0) {
            coteTrouvee = val;
            break;
          }
        }
      }
      if (coteTrouvee != null) {
        cotes[num!] = coteTrouvee;
      }
    }

    if (cotes.length < 6) return const [];
    final List<MapEntry<int, double>> tries = cotes.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    return tries.take(6).map((e) => e.key).toList();
  }

  static List<int> _extraireSuitePronostic(String texte, CibleLonaci cible) {
    final List<String> motsCles = [
      'pronostic',
      'notre selection',
      'notre choix',
      'synthese',
      'favoris',
      'base',
      'conseil',
      'quinte',
    ];

    final List<String> lignes = texte.split('\n');
    final List<String> zonesPrioritaires = [];

    for (int i = 0; i < lignes.length; i++) {
      final String norm = normaliser(lignes[i]);
      if (motsCles.any((m) => norm.contains(m))) {
        final int fin = (i + 6 < lignes.length) ? i + 6 : lignes.length;
        zonesPrioritaires.add(lignes.sublist(i, fin).join(' '));
      }
    }

    for (final String zone in zonesPrioritaires) {
      final List<int> nums = _chercherSequence(zone, cible);
      if (nums.length >= 6) return nums.take(6).toList();
    }

    return _chercherSequence(texte, cible);
  }

  static List<int> _chercherSequence(String bloc, CibleLonaci cible) {
    final String propre = bloc
        .replaceAll(RegExp(r'\b\d{1,2}\s*h\s*\d{2}\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\b\d{3,4}\s*m\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\b\d{1,2}/\d{1,2}(?:/\d{2,4})?\b'), ' ')
        .replaceAll(RegExp(r'\b\d+\s*€'), ' ');

    final RegExp motifSuite = RegExp(
      r'(?:^|[^\d.,])(\d{1,2}(?:\s*[-–/·,;]\s*\d{1,2}){5,9})(?:$|[^\d.,])',
    );

    for (final RegExpMatch m in motifSuite.allMatches(propre)) {
      final String brut = m.group(1)!;
      final List<int> candidats = RegExp(r'\d{1,2}')
          .allMatches(brut)
          .map((x) => int.parse(x.group(0)!))
          .where((n) => _numeroValide(n, cible))
          .toList();

      final List<int> uniques = [];
      for (final int n in candidats) {
        if (!uniques.contains(n)) uniques.add(n);
      }
      if (uniques.length >= 6) {
        return uniques.take(6).toList();
      }
    }
    return const [];
  }

  static bool _numeroValide(int? n, CibleLonaci cible) {
    if (n == null || n < 1 || n > cible.maxPartants) return false;
    if (cible.nonPartants.contains(n)) return false;
    return true;
  }
}
