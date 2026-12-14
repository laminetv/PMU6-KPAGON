import '../services/lecteur_pronostic.dart';
import 'cible_lonaci.dart';

class ExtracteurIntelligent {
  static final RegExp _motifRef =
      RegExp(r'\bR\s*(\d{1,2})\s*C\s*(\d{1,2})\b', caseSensitive: false);

  static final RegExp _seulNombre = RegExp(r'^\d{1,2}$');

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
      final List<int> parCotes = _extraireParCotes(htmlPage, textePage, cible);
      if (parCotes.length >= 6 && !_suiteFausse(parCotes)) {
        return parCotes.take(8).toList();
      }
    }

    final List<int> parBloc = _extraireParBloc(textePage, cible);
    if (parBloc.length >= 6 && !_suiteFausse(parBloc)) {
      return parBloc.take(8).toList();
    }

    final List<int> parProno =
        _extraireSuitePronostic(textePage, cible, minLongueur: 6);
    if (parProno.length >= 6 && !_suiteFausse(parProno)) {
      return parProno.take(8).toList();
    }

    if (!modeCotes) {
      final List<int> secoursCotes =
          _extraireParCotes(htmlPage, textePage, cible);
      if (secoursCotes.length >= 6 && !_suiteFausse(secoursCotes)) {
        return secoursCotes.take(8).toList();
      }
    }

    final List<int> pronoCourt =
        _extraireSuitePronostic(textePage, cible, minLongueur: 3);
    if (pronoCourt.length >= 3 && !_suiteFausse(pronoCourt)) return pronoCourt;

    if (modeCotes) {
      final List<int> cotesCourtes =
          _extraireParCotes(htmlPage, textePage, cible);
      if (cotesCourtes.length >= 3 && !_suiteFausse(cotesCourtes)) {
        return cotesCourtes;
      }
    }

    return const [];
  }

  // Suite croissante qui commence par 1, 2, 3, 4 (ou 1 à 6) : liste de rangs ou de
  // navigation, jamais un pronostic. Vérifie les 4 premiers numéros.
  static bool _suiteFausse(List<int> nums) {
    if (nums.length < 4) return false;
    for (int i = 0; i < 4; i++) {
      if (nums[i] != i + 1) return false;
    }
    return true;
  }

  static bool _correspondCourse(String texte, CibleLonaci cible) {
    final String norm = normaliser(texte);
    final String ref = cible.reference.toLowerCase();
    final String refZero =
        'r${cible.reunion.toString().padLeft(2, '0')}c${cible.course.toString().padLeft(2, '0')}';
    final String rcEspace = 'r${cible.reunion} c${cible.course}';
    final String rcLong = 'reunion ${cible.reunion} course ${cible.course}';
    final String hippo = normaliser(cible.hippodrome)
        .replaceAll('paris-', '')
        .replaceAll('paris ', '');
    final String prix = normaliser(cible.nomPrix);

    final bool aRef = norm.replaceAll(' ', '').contains(ref) ||
        norm.replaceAll(' ', '').contains(refZero) ||
        norm.contains(rcEspace) ||
        norm.contains(rcLong);
    final bool aHippo = hippo.length >= 3 && norm.contains(hippo);
    final bool aPrix = prix.length >= 5 && norm.contains(prix);

    if (aPrix) return true;
    if (aRef && aHippo) return true;
    if (aRef &&
        (norm.contains('pronostic') ||
            norm.contains('quinte') ||
            norm.contains('cote'))) {
      return true;
    }
    if (cible.reunion == 1 && aHippo && norm.contains('quinte')) {
      return true;
    }
    return false;
  }

  static List<int> _extraireParBloc(String texte, CibleLonaci cible) {
    final List<RegExpMatch> refs = _motifRef.allMatches(texte).toList();

    for (int i = 0; i < refs.length; i++) {
      final RegExpMatch m = refs[i];
      final int r = int.parse(m.group(1)!);
      final int c = int.parse(m.group(2)!);
      if (r != cible.reunion || c != cible.course) continue;

      final int fin = i + 1 < refs.length ? refs[i + 1].start : texte.length;
      final String bloc = texte.substring(m.end, fin);

      final List<int> nums = [];
      for (final String ligne in bloc.split('\n')) {
        final String l = ligne.trim();
        if (!_seulNombre.hasMatch(l)) continue;
        final int n = int.parse(l);
        if (!_numeroValide(n, cible)) continue;
        if (!nums.contains(n)) nums.add(n);
        if (nums.length >= 8) return nums;
      }
    }
    return const [];
  }

  static List<int> _extraireParCotes(
    String html,
    String texte,
    CibleLonaci cible,
  ) {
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
          if (val != null && val >= 1.1 && val < 500.0) {
            coteTrouvee = val;
            break;
          }
        }
      }
      if (coteTrouvee != null) {
        cotes[num!] = coteTrouvee;
      }
    }

    if (cotes.length < 4) {
      final List<String> lignes = texte
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();

      for (int i = 0; i < lignes.length; i++) {
        final String l = lignes[i];
        if (!_seulNombre.hasMatch(l)) continue;
        final int? num = int.tryParse(l);
        if (!_numeroValide(num, cible) || cotes.containsKey(num)) continue;

        final int limite = (i + 6 < lignes.length) ? i + 6 : lignes.length;
        for (int j = i + 1; j < limite; j++) {
          final String suiv = lignes[j];
          if (_seulNombre.hasMatch(suiv)) break;
          if (normaliser(suiv).contains('non partant') || suiv == 'NP') break;

          final RegExpMatch? mCote =
              RegExp(r'\b(\d{1,3}[.,]\d{1,2})\b').firstMatch(suiv);
          if (mCote != null) {
            final double? val = lireNombre(mCote.group(1)!, exact: true);
            if (val != null && val >= 1.1 && val < 500.0) {
              cotes[num!] = val;
              break;
            }
          }
        }
      }
    }

    if (cotes.length < 3) return const [];
    final List<MapEntry<int, double>> tries = cotes.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    return tries.take(8).map((e) => e.key).toList();
  }

  static List<int> _extraireSuitePronostic(
    String texte,
    CibleLonaci cible, {
    int minLongueur = 6,
  }) {
    final List<String> motsCles = [
      'pronostic',
      'notre selection',
      'notre choix',
      'synthese',
      'favoris',
      'base',
      'conseil',
      'quinte',
      normaliser(cible.nomPrix),
    ];

    final List<String> lignes = texte.split('\n');
    final List<String> zonesPrioritaires = [];

    for (int i = 0; i < lignes.length; i++) {
      final String norm = normaliser(lignes[i]);
      if (motsCles.any((m) => m.isNotEmpty && norm.contains(m))) {
        final int debut = (i - 1 >= 0) ? i - 1 : 0;
        final int fin = (i + 6 < lignes.length) ? i + 6 : lignes.length;
        zonesPrioritaires.add(lignes.sublist(debut, fin).join(' '));
      }
    }

    for (final String zone in zonesPrioritaires) {
      final List<int> nums =
          _chercherSequence(zone, cible, minLongueur: minLongueur);
      if (nums.length >= minLongueur) return nums.take(8).toList();
    }

    return _chercherSequence(texte, cible, minLongueur: minLongueur);
  }

  static List<int> _chercherSequence(
    String bloc,
    CibleLonaci cible, {
    int minLongueur = 6,
  }) {
    final String propre = bloc
        .replaceAll(RegExp(r'\b\d{1,2}\s*h\s*\d{2}\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\b\d{3,4}\s*m\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\b\d{1,2}/\d{1,2}(?:/\d{2,4})?\b'), ' ')
        .replaceAll(RegExp(r'\b\d+\s*€'), ' ');

    final int minSeparateurs = minLongueur - 1;
    final RegExp motifSuite = RegExp(
      r'(?:^|[^\d.,])(\d{1,2}(?:\s*[-–/·,;]\s*\d{1,2}){' +
          minSeparateurs.toString() +
          r',9})(?:$|[^\d.,])',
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
      if (uniques.length >= minLongueur && !_suiteFausse(uniques)) {
        return uniques.take(8).toList();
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
