import 'dart:async';
import 'dart:convert';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:http/http.dart' as http;
import '../models/site.dart';
import '../services/lecteur_pronostic.dart';
import '../services/lecteur_site.dart';
import 'cible_lonaci.dart';
import 'extracteur_intelligent.dart';
import 'localisateur_url.dart';

class CollecteurPrincipal implements LecteurPronostic {
  CollecteurPrincipal(this._nomSite, {this.categorie = Categorie.presse});

  final String _nomSite;
  final Categorie categorie;

  static const String _googleApiKey = 'REMPLACER_PAR_LA_NOUVELLE_CLE';
  static const String _googleCx = 'f1499834b9c6d48b7';
  static const int _plafondRequetesJour = 90;

  static const String _userAgentDesktop =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';

  static Future<void> _fileAttenteWebView = Future<void>.value();

  static String _jourCourant = '';
  static int _compteurGoogleJour = 0;
  static final Map<String, List<String>> _cacheUrlsCourseSite = {};
  static final Map<String, DateTime> _derniereRequeteGoogle = {};

  @override
  String get nomSite => _nomSite;

  static void _verifierJour(DateTime date) {
    final String cleJour = '${date.year}-${date.month}-${date.day}';
    if (_jourCourant != cleJour) {
      _jourCourant = cleJour;
      _compteurGoogleJour = 0;
      _cacheUrlsCourseSite.clear();
      _derniereRequeteGoogle.clear();
    }
  }

  @override
  Future<ResultatCourse> lire(
    InfoCourse course,
    DateTime date,
    String adresse,
  ) async {
    try {
      return await _executerLecture(course, date, adresse);
    } catch (_) {
      return const ResultatCourse(EtatSite.inaccessible);
    }
  }

  Future<ResultatCourse> _executerLecture(
    InfoCourse course,
    DateTime date,
    String adresse,
  ) async {
    _verifierJour(date);

    final CibleLonaci cible = CibleLonaci.depuisCourse(course, date);
    final bool modeCotes = categorie == Categorie.cotes;
    final String domaine = LocalisateurUrl.domaineDe(adresse);
    final String cleCache = '${_jourCourant}_${cible.reference}_$domaine';

    final Set<String> dejaVues = {};
    bool auMoinsUnePageAccessible = false;
    List<int> meilleurPartiel = const [];

    final List<String> urlsConnues = _cacheUrlsCourseSite[cleCache] ?? const [];
    for (final String url in urlsConnues) {
      if (!dejaVues.add(url)) continue;
      final _ContenuPage? page = await _chargerEnFile(url, cible: cible);
      if (page == null) continue;
      auMoinsUnePageAccessible = true;
      final List<int> nums = ExtracteurIntelligent.extraire(
        page.texte,
        page.html,
        cible,
        modeCotes: modeCotes,
      );
      if (nums.length >= 6) {
        return ResultatCourse.numeros(
          EtatSite.accessibleAvecPronostic,
          nums.take(8).toList(),
        );
      }
      if (nums.length > meilleurPartiel.length) meilleurPartiel = nums;
    }

    final List<String> requetes = LocalisateurUrl.requetesGoogle(
      _nomSite,
      adresse,
      cible,
      categorie: categorie,
    );

    for (final String q in requetes) {
      final _ReponseGoogle rep =
          await _interrogerGoogle(q, domaine, cible, modeCotes);

      if (rep.numerosDirects.length >= 6) {
        return ResultatCourse.numeros(
          EtatSite.accessibleAvecPronostic,
          rep.numerosDirects.take(8).toList(),
        );
      }
      if (rep.numerosDirects.length > meilleurPartiel.length) {
        meilleurPartiel = rep.numerosDirects;
      }

      for (final String url in rep.liens) {
        _memoriserUrl(cleCache, url);
        if (!dejaVues.add(url)) continue;
        final _ContenuPage? page = await _chargerEnFile(url, cible: cible);
        if (page == null) continue;
        auMoinsUnePageAccessible = true;
        final List<int> nums = ExtracteurIntelligent.extraire(
          page.texte,
          page.html,
          cible,
          modeCotes: modeCotes,
        );
        if (nums.length >= 6) {
          return ResultatCourse.numeros(
            EtatSite.accessibleAvecPronostic,
            nums.take(8).toList(),
          );
        }
        if (nums.length > meilleurPartiel.length) meilleurPartiel = nums;
      }
    }

    for (final String url
        in LocalisateurUrl.candidatsDirects(_nomSite, adresse, cible)) {
      if (!dejaVues.add(url)) continue;
      final _ContenuPage? page = await _chargerEnFile(url, cible: cible);
      if (page == null) continue;
      auMoinsUnePageAccessible = true;
      final List<int> nums = ExtracteurIntelligent.extraire(
        page.texte,
        page.html,
        cible,
        modeCotes: modeCotes,
      );
      if (nums.length >= 6) {
        _memoriserUrl(cleCache, url);
        return ResultatCourse.numeros(
          EtatSite.accessibleAvecPronostic,
          nums.take(8).toList(),
        );
      }
      if (nums.length > meilleurPartiel.length) meilleurPartiel = nums;
    }

    if (_compteurGoogleJour >= _plafondRequetesJour) {
      for (final String urlDdg in LocalisateurUrl.candidatsSecoursDuckDuckGo(
          adresse, cible, categorie: categorie)) {
        final _ContenuPage? page = await _chargerEnFile(urlDdg);
        if (page == null) continue;
        final List<int> nums = ExtracteurIntelligent.extraire(
          page.texte,
          page.html,
          cible,
          modeCotes: modeCotes,
        );
        if (nums.length >= 6) {
          return ResultatCourse.numeros(
            EtatSite.accessibleAvecPronostic,
            nums.take(8).toList(),
          );
        }
      }
    }

    if (meilleurPartiel.length >= 3) {
      return ResultatCourse.numeros(
        EtatSite.accessibleAvecPronostic,
        meilleurPartiel,
      );
    }

    return ResultatCourse(
      auMoinsUnePageAccessible
          ? EtatSite.accessibleSansPronostic
          : EtatSite.inaccessible,
    );
  }

  static void _memoriserUrl(String cleCache, String url) {
    final List<String> liste =
        _cacheUrlsCourseSite.putIfAbsent(cleCache, () => []);
    if (!liste.contains(url) && liste.length < 4) {
      liste.add(url);
    }
  }

  Future<_ReponseGoogle> _interrogerGoogle(
    String requete,
    String domaine,
    CibleLonaci cible,
    bool modeCotes,
  ) async {
    if (_compteurGoogleJour >= _plafondRequetesJour) {
      return const _ReponseGoogle(liens: [], numerosDirects: []);
    }

    final DateTime maintenant = DateTime.now();
    final DateTime? precedent = _derniereRequeteGoogle[requete];
    if (precedent != null && maintenant.difference(precedent).inMinutes < 45) {
      return const _ReponseGoogle(liens: [], numerosDirects: []);
    }

    _derniereRequeteGoogle[requete] = maintenant;
    _compteurGoogleJour++;

    try {
      final Uri uri = Uri.https('www.googleapis.com', '/customsearch/v1', {
        'key': _googleApiKey,
        'cx': _googleCx,
        'q': requete,
        'num': '8',
        'lr': 'lang_fr',
      });

      final http.Response res =
          await http.get(uri).timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) {
        return const _ReponseGoogle(liens: [], numerosDirects: []);
      }

      final Map<String, dynamic> data =
          jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final List<dynamic> items = (data['items'] as List<dynamic>?) ?? const [];

      final List<String> liens = [];
      final StringBuffer texteSnippets = StringBuffer();

      for (final dynamic item in items) {
        if (item is! Map<String, dynamic>) continue;
        final String lien = (item['link'] ?? '').toString();
        final String titre = (item['title'] ?? '').toString();
        final String snippet = (item['snippet'] ?? '').toString();

        if (lien.isNotEmpty && (domaine.isEmpty || lien.contains(domaine))) {
          if (!liens.contains(lien) && liens.length < 3) {
            liens.add(lien);
          }
          texteSnippets.writeln(titre);
          texteSnippets.writeln(snippet);
        }
      }

      final List<int> numerosDirects = ExtracteurIntelligent.extraire(
        texteSnippets.toString(),
        '',
        cible,
        modeCotes: modeCotes,
      );

      return _ReponseGoogle(liens: liens, numerosDirects: numerosDirects);
    } catch (_) {
      return const _ReponseGoogle(liens: [], numerosDirects: []);
    }
  }

  Future<_ContenuPage?> _chargerEnFile(
    String url, {
    CibleLonaci? cible,
  }) {
    final Completer<_ContenuPage?> completer = Completer<_ContenuPage?>();
    _fileAttenteWebView = _fileAttenteWebView.then((_) async {
      try {
        final _ContenuPage? page =
            await _chargerAvecNavigateur(url, cible: cible);
        if (!completer.isCompleted) completer.complete(page);
      } catch (_) {
        if (!completer.isCompleted) completer.complete(null);
      }
    });
    return completer.future;
  }

  Future<_ContenuPage?> _chargerAvecNavigateur(
    String url, {
    CibleLonaci? cible,
  }) async {
    final Completer<_ContenuPage?> resultat = Completer<_ContenuPage?>();
    Timer? minuteur;
    bool charge = false;
    final bool estRechercheRapide = url.contains('duckduckgo.com');

    final HeadlessInAppWebView navigateur = HeadlessInAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(url)),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        userAgent: _userAgentDesktop,
        preferredContentMode: UserPreferredContentMode.DESKTOP,
      ),
      onLoadStop: (controleur, _) {
        if (charge) return;
        charge = true;
        int essais = 0;
        minuteur = Timer.periodic(const Duration(milliseconds: 800), (t) async {
          essais++;
          try {
            final dynamic brutTexte = await controleur.evaluateJavascript(
              source: 'document.body ? document.body.innerText : ""',
            );
            final dynamic brutHtml = await controleur.evaluateJavascript(
              source:
                  'document.documentElement ? document.documentElement.outerHTML : ""',
            );
            final String texte = brutTexte?.toString() ?? '';
            final String html = brutHtml?.toString() ?? '';

            if (texte.trim().length > 200 ||
                essais >= (estRechercheRapide ? 3 : 6)) {
              t.cancel();
              if (!resultat.isCompleted) {
                resultat.complete(_ContenuPage(texte: texte, html: html));
              }
            }
          } catch (_) {
            if (essais >= 6) {
              t.cancel();
              if (!resultat.isCompleted) resultat.complete(null);
            }
          }
        });
      },
      onReceivedError: (_, __, ___) {
        if (!resultat.isCompleted) resultat.complete(null);
      },
    );

    try {
      await navigateur.run();
      return await resultat.future.timeout(
        Duration(seconds: estRechercheRapide ? 10 : 15),
        onTimeout: () => null,
      );
    } catch (_) {
      return null;
    } finally {
      minuteur?.cancel();
      await navigateur.dispose();
    }
  }
}

class _ContenuPage {
  const _ContenuPage({required this.texte, required this.html});
  final String texte;
  final String html;
}

class _ReponseGoogle {
  const _ReponseGoogle({required this.liens, required this.numerosDirects});
  final List<String> liens;
  final List<int> numerosDirects;
}
