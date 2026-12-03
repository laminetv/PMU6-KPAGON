import 'dart:async';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'lecteur_site.dart';

// Lit pmu.lonacionline.ci avec un navigateur invisible.
// Ne garde que la Nationale 1 et la Nationale 2.
// Course à venir : « Attelé-2700m-18 Partants ».
// Course terminée : « Rouge à l'arrivée 12-10-11-6-2 » ou « Fin de course ».
class LecteurLonacionline implements LecteurSite {
  static const String _adresse = 'https://pmu.lonacionline.ci/mobile/#/home';

  static final RegExp _motifArrivee =
      RegExp(r'fin\s+de\s+course|arriv', caseSensitive: false);

  static final RegExp _motifExclu =
      RegExp(r'non\s*partant|disqualif', caseSensitive: false);

  @override
  String get nom => 'lonacionline.ci';

  @override
  Future<InfosJour> lire() async {
    final Completer<String> resultat = Completer<String>();
    Timer? minuteur;
    bool demarre = false;

    final HeadlessInAppWebView navigateur = HeadlessInAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(_adresse)),
      initialSettings: InAppWebViewSettings(javaScriptEnabled: true),
      onLoadStop: (controleur, url) {
        if (demarre) return;
        demarre = true;
        int essais = 0;
        minuteur = Timer.periodic(const Duration(seconds: 1), (t) async {
          essais++;
          try {
            final dynamic brut = await controleur.evaluateJavascript(
              source: 'document.body ? document.body.innerText : ""',
            );
            final String texte = brut?.toString() ?? '';
            final bool pret =
                RegExp(r'Nationale\s*[12]', caseSensitive: false).hasMatch(texte) &&
                    (texte.toLowerCase().contains('partants') ||
                        _motifArrivee.hasMatch(texte));
            if (pret) {
              t.cancel();
              if (!resultat.isCompleted) resultat.complete(texte);
              return;
            }
          } catch (_) {
            // on réessaie à la prochaine seconde
          }
          if (essais >= 30) {
            t.cancel();
            if (!resultat.isCompleted) {
              resultat.completeError('Courses non affichées après 30 secondes');
            }
          }
        });
      },
    );

    try {
      await navigateur.run();
      final String texte =
          await resultat.future.timeout(const Duration(seconds: 60));
      return _analyser(texte);
    } finally {
      minuteur?.cancel();
      await navigateur.dispose();
    }
  }

  InfosJour _analyser(String texte) {
    final List<RegExpMatch> titres =
        RegExp(r'Nationale\s*(\d)', caseSensitive: false)
            .allMatches(texte)
            .toList();
    final int? finListe =
        RegExp(r'Toutes\s+les\s+courses', caseSensitive: false)
            .firstMatch(texte)
            ?.start;

    InfoCourse? course1;
    InfoCourse? course2;

    for (int i = 0; i < titres.length; i++) {
      final String? numero = titres[i].group(1);
      if (numero != '1' && numero != '2') continue;

      int fin = (i + 1 < titres.length) ? titres[i + 1].start : texte.length;
      if (finListe != null && finListe > titres[i].end && finListe < fin) {
        fin = finListe;
      }

      final InfoCourse? course =
          _lireBloc(texte.substring(titres[i].end, fin));
      if (numero == '1') {
        course1 ??= course;
      } else {
        course2 ??= course;
      }
    }

    return InfosJour(course1: course1, course2: course2);
  }

  InfoCourse? _lireBloc(String texteBrut) {
    final String bloc = texteBrut.replaceAll(RegExp(r'-\s*\n\s*(?=\d)'), '-');

    final RegExpMatch? heure =
        RegExp(r'(\d{1,2})\s*h\s*(\d{2})').firstMatch(bloc);
    if (heure == null) return null;

    final RegExpMatch? detail = RegExp(
      r'([^\s\-–]+)\s*[-–]\s*(\d+)\s*m\s*[-–]\s*(\d+)\s*Partants',
      caseSensitive: false,
    ).firstMatch(bloc);

    final bool finie = _motifArrivee.hasMatch(bloc);

    if (detail == null && !finie) return null;

    List<int> arrivee = [];
    if (finie) {
      final RegExpMatch? a =
          RegExp(r'(\d{1,2}(?:\s*-\s*\d{1,2}){2,})').firstMatch(bloc);
      if (a != null) {
        arrivee = RegExp(r'\d{1,2}')
            .allMatches(a.group(1)!)
            .map((m) => int.parse(m.group(0)!))
            .toList();
      }
    }

    // Non-partants et disqualifiés annoncés dans le bloc (repérage provisoire)
    final Set<int> exclus = {};
    for (final RegExp motif in [
      RegExp(r'(\d{1,2})\s*(?:-|:|\.)?\s*non\s*partant', caseSensitive: false),
      RegExp(r'non\s*partant\s*(?:-|:|n°|n)?\s*(\d{1,2})',
          caseSensitive: false),
      RegExp(r'(\d{1,2})[^\n\d]{0,30}disqualif', caseSensitive: false),
    ]) {
      for (final RegExpMatch m in motif.allMatches(bloc)) {
        final int? k = int.tryParse(m.group(1)!);
        if (k != null && k >= 1 && k <= 30) exclus.add(k);
      }
    }

    final RegExpMatch? ref =
        RegExp(r'\bR\s*(\d+)\s*C\s*(\d+)\b').firstMatch(bloc);
    final String reference =
        ref == null ? '' : 'R${ref.group(1)}C${ref.group(2)}';

    final List<String> lignes = bloc
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .where((l) => !RegExp(r'^R\s*\d+(\s*C\s*\d+)?$').hasMatch(l))
        .where((l) => !RegExp(r'^C\s*\d+$').hasMatch(l))
        .where((l) => !RegExp(r'^\d{1,2}\s*h\s*\d{2}$').hasMatch(l))
        .where((l) => !RegExp(r'^\d{1,2}(\s*-\s*\d{1,2})+$').hasMatch(l))
        .where((l) => !l.toLowerCase().contains('partants'))
        .where((l) => !_motifArrivee.hasMatch(l))
        .where((l) => !_motifExclu.hasMatch(l))
        .where((l) => !RegExp(
              r'^(quint|quart|tierc|multi|2\s*sur\s*4|coupl|pick)',
              caseSensitive: false,
            ).hasMatch(l))
        .toList();

    return InfoCourse(
      reference: reference,
      hippodrome: lignes.isNotEmpty ? lignes[0] : '',
      nom: lignes.length > 1 ? lignes[1] : '',
      heure: '${heure.group(1)}h${heure.group(2)}',
      discipline: detail?.group(1) ?? '',
      distance: detail == null ? '' : '${detail.group(2)} m',
      partants: detail?.group(3) ?? '',
      arrivee: arrivee,
      nonPartants: exclus.toList()..sort(),
    );
  }
}
