import 'dart:async';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'lecteur_site.dart';

// Lit le site pmu.lonacionline.ci avec un navigateur invisible (sans écran).
// Ne garde que la Nationale 1 et la Nationale 2.
class LecteurLonacionline implements LecteurSite {
  static const String _adresse = 'https://pmu.lonacionline.ci/mobile/#/home';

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
        // Toutes les secondes, on regarde si les courses sont apparues
        minuteur = Timer.periodic(const Duration(seconds: 1), (t) async {
          essais++;
          try {
            final dynamic brut = await controleur.evaluateJavascript(
              source: 'document.body ? document.body.innerText : ""',
            );
            final String texte = brut?.toString() ?? '';
            final bool pret =
                RegExp(r'Nationale\s*2', caseSensitive: false).hasMatch(texte) &&
                    texte.toLowerCase().contains('partants');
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

  // Découpe le texte de la page en blocs « Nationale 1 », « Nationale 2 »...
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

  // Extrait les informations d'une course à partir de son bloc de texte
  InfoCourse? _lireBloc(String bloc) {
    final RegExpMatch? heure =
        RegExp(r'(\d{1,2})\s*h\s*(\d{2})').firstMatch(bloc);
    final RegExpMatch? detail = RegExp(
      r'([^\s\-–]+)\s*[-–]\s*(\d+)\s*m\s*[-–]\s*(\d+)\s*Partants',
      caseSensitive: false,
    ).firstMatch(bloc);
    if (heure == null || detail == null) return null;

    final RegExpMatch? ref =
        RegExp(r'\bR\s*(\d+)\s*C\s*(\d+)\b').firstMatch(bloc);
    final String reference =
        ref == null ? '' : 'R${ref.group(1)}C${ref.group(2)}';

    // Les lignes restantes : l'hippodrome, puis le nom du prix
    final List<String> lignes = bloc
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .where((l) => !RegExp(r'^R\s*\d+(\s*C\s*\d+)?$').hasMatch(l))
        .where((l) => !RegExp(r'^C\s*\d+$').hasMatch(l))
        .where((l) => !RegExp(r'^\d{1,2}\s*h\s*\d{2}$').hasMatch(l))
        .where((l) => !l.toLowerCase().contains('partants'))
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
      discipline: detail.group(1) ?? '',
      distance: '${detail.group(2)} m',
      partants: detail.group(3) ?? '',
    );
  }
}
