import 'dart:async';
import 'dart:convert';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:http/http.dart' as http;
import '../models/site.dart';
import 'lecteur_pronostic.dart';

class PageLue {
  final bool repondu;
  final List<int> numeros;
  const PageLue(this.repondu, this.numeros);
}

String adresseComplete(String adresse) {
  final String a = adresse.trim();
  if (a.isEmpty) return '';
  return a.startsWith('http://') || a.startsWith('https://')
      ? a
      : 'https://$a';
}

// Essaie 3 façons d'obtenir la page, dans l'ordre :
// 1. téléchargement simple ; 2. navigateur invisible avec JavaScript ;
// 3. version ordinateur. S'arrête dès que 5 numéros sont trouvés.
Future<PageLue> lirePage(
  String adresse,
  List<int>? Function(String html) extraire,
) async {
  final String url = adresseComplete(adresse);
  if (url.isEmpty) return const PageLue(false, []);

  final List<Future<String?> Function(String)> protocoles = [
    (u) => telecharger(u),
    _navigateur,
    _ordinateur,
  ];

  bool repondu = false;
  for (final Future<String?> Function(String) protocole in protocoles) {
    String? html;
    try {
      html = await protocole(url);
    } catch (_) {
      html = null;
    }
    if (html == null || html.trim().isEmpty) continue;
    repondu = true;
    final List<int>? numeros = extraire(html);
    if (numeros != null && numeros.length >= 5) {
      return PageLue(true, numeros);
    }
  }
  return PageLue(repondu, const []);
}

ResultatCourse resultatDePage(PageLue p) {
  if (p.numeros.length >= 5) {
    return ResultatCourse.numeros(EtatSite.accessibleAvecPronostic, p.numeros);
  }
  return ResultatCourse(
    p.repondu ? EtatSite.accessibleSansPronostic : EtatSite.inaccessible,
  );
}

Future<String?> _navigateur(String url) async {
  final Completer<String?> resultat = Completer<String?>();
  Timer? minuteur;

  final HeadlessInAppWebView navigateur = HeadlessInAppWebView(
    initialUrlRequest: URLRequest(url: WebUri(url)),
    initialSettings: InAppWebViewSettings(javaScriptEnabled: true),
    onLoadStop: (controleur, _) {
      // 5 secondes pour laisser le JavaScript afficher les pronostics
      minuteur = Timer(const Duration(seconds: 5), () async {
        try {
          final dynamic brut = await controleur.evaluateJavascript(
            source: 'document.documentElement.outerHTML',
          );
          if (!resultat.isCompleted) resultat.complete(brut?.toString());
        } catch (_) {
          if (!resultat.isCompleted) resultat.complete(null);
        }
      });
    },
  );

  try {
    await navigateur.run();
    return await resultat.future
        .timeout(const Duration(seconds: 30), onTimeout: () => null);
  } catch (_) {
    return null;
  } finally {
    minuteur?.cancel();
    await navigateur.dispose();
  }
}

Future<String?> _ordinateur(String url) async {
  final http.Response reponse = await http.get(
    Uri.parse(url),
    headers: const {
      'User-Agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
              '(KHTML, like Gecko) Chrome/120.0 Safari/537.36',
      'Accept-Language': 'fr-FR,fr;q=0.9',
    },
  ).timeout(const Duration(seconds: 20));

  if (reponse.statusCode != 200) return null;
  return utf8.decode(reponse.bodyBytes, allowMalformed: true);
}
