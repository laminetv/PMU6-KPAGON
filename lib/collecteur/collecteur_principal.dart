import 'dart:async';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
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

  static const String _userAgentDesktop =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';

  static const int _maxLiensParRecherche = 3;

  static Future<void> _fileAttente = Future<void>.value();

  @override
  String get nomSite => _nomSite;

  @override
  Future<ResultatCourse> lire(
    InfoCourse course,
    DateTime date,
    String adresse,
  ) {
    final Completer<ResultatCourse> completer = Completer<ResultatCourse>();
    _fileAttente = _fileAttente.then((_) async {
      try {
        final ResultatCourse res =
            await _executerLecture(course, date, adresse);
        if (!completer.isCompleted) completer.complete(res);
      } catch (_) {
        if (!completer.isCompleted) {
          completer.complete(const ResultatCourse(EtatSite.inaccessible));
        }
      }
    });
    return completer.future;
  }

  Future<ResultatCourse> _executerLecture(
    InfoCourse course,
    DateTime date,
    String adresse,
  ) async {
    final CibleLonaci cible = CibleLonaci.depuisCourse(course, date);
    final List<String> candidats = LocalisateurUrl.candidatsPour(
      _nomSite,
      adresse,
      cible,
      categorie: categorie,
    );
    final bool modeCotes = categorie == Categorie.cotes;
    final String domaine = _domaineDe(adresse);

    final Set<String> dejaVues = {};
    bool auMoinsUnePageAccessible = false;
    List<int> meilleurPartiel = const [];

    for (final String candidat in candidats) {
      if (LocalisateurUrl.estRecherche(candidat)) {
        final _ResultatRecherche recherche =
            await _analyserRecherche(candidat, domaine, cible, modeCotes);

        if (recherche.numerosDirects.length >= 6) {
          return ResultatCourse.numeros(
            EtatSite.accessibleAvecPronostic,
            recherche.numerosDirects.take(8).toList(),
          );
        }
        if (recherche.numerosDirects.length > meilleurPartiel.length) {
          meilleurPartiel = recherche.numerosDirects;
        }

        for (final String url in recherche.liens) {
          if (!dejaVues.add(url)) continue;

          final _ContenuPage? page =
              await _chargerAvecNavigateur(url, cible: cible);
          if (page == null) continue;
          auMoinsUnePageAccessible = true;

          final List<int> numeros = ExtracteurIntelligent.extraire(
            page.texte,
            page.html,
            cible,
            modeCotes: modeCotes,
          );

          if (numeros.length >= 6) {
            return ResultatCourse.numeros(
              EtatSite.accessibleAvecPronostic,
              numeros.take(8).toList(),
            );
          }
          if (numeros.length > meilleurPartiel.length) {
            meilleurPartiel = numeros;
          }
        }
      } else {
        if (!dejaVues.add(candidat)) continue;

        final _ContenuPage? page =
            await _chargerAvecNavigateur(candidat, cible: cible);
        if (page == null) continue;
        auMoinsUnePageAccessible = true;

        final List<int> numeros = ExtracteurIntelligent.extraire(
          page.texte,
          page.html,
          cible,
          modeCotes: modeCotes,
        );

        if (numeros.length >= 6) {
          return ResultatCourse.numeros(
            EtatSite.accessibleAvecPronostic,
            numeros.take(8).toList(),
          );
        }
        if (numeros.length > meilleurPartiel.length) {
          meilleurPartiel = numeros;
        }
      }
    }

    // Si aucun pronostic complet (>= 6) n'a été trouvé, on garde un pronostic partiel (3 à 5 chevaux)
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

  Future<_ResultatRecherche> _analyserRecherche(
    String urlRecherche,
    String domaine,
    CibleLonaci cible,
    bool modeCotes,
  ) async {
    if (domaine.isEmpty) {
      return const _ResultatRecherche(liens: [], numerosDirects: []);
    }

    // Petite pause anti-blocage entre deux recherches DuckDuckGo
    await Future<void>.delayed(const Duration(milliseconds: 600));

    final _ContenuPage? page = await _chargerAvecNavigateur(urlRecherche);
    if (page == null) {
      return const _ResultatRecherche(liens: [], numerosDirects: []);
    }

    // 1. Extraction directe depuis les résumés (snippets) de recherche
    final List<int> numerosSnippets = ExtracteurIntelligent.extraire(
      page.texte,
      page.html,
      cible,
      modeCotes: modeCotes,
    );

    // 2. Extraction des liens vers le site cible
    final List<String> liens = [];
    final RegExp balise = RegExp(r'<a\b([^>]*)>', caseSensitive: false);
    final RegExp href = RegExp(r'href="([^"]+)"');

    for (final RegExpMatch m in balise.allMatches(page.html)) {
      final String attributs = m.group(1)!;
      if (!attributs.contains('result__a')) continue;
      final RegExpMatch? h = href.firstMatch(attributs);
      if (h == null) continue;

      final String lien = _lienReel(h.group(1)!.replaceAll('&amp;', '&'));
      if (lien.isEmpty) continue;

      final String hote = (Uri.tryParse(lien)?.host ?? '')
          .toLowerCase()
          .replaceFirst(RegExp(r'^www\.'), '');
      if (hote.contains(domaine) && !liens.contains(lien)) {
        liens.add(lien);
      }
      if (liens.length >= _maxLiensParRecherche) break;
    }

    return _ResultatRecherche(
      liens: liens,
      numerosDirects: numerosSnippets,
    );
  }

  static String _lienReel(String href) {
    try {
      final RegExpMatch? u = RegExp(r'uddg=([^&]+)').firstMatch(href);
      final String brut =
          u != null ? Uri.decodeComponent(u.group(1)!) : href;
      final String complet = brut.startsWith('//') ? 'https:$brut' : brut;
      return complet.startsWith('http') ? complet : '';
    } catch (_) {
      return '';
    }
  }

  static String _domaineDe(String adresse) {
    final String a = adresse.trim();
    if (a.isEmpty) return '';
    final String avec = a.startsWith('http') ? a : 'https://$a';
    return (Uri.tryParse(avec)?.host ?? '')
        .toLowerCase()
        .replaceFirst(RegExp(r'^www\.'), '');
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
        minuteur = Timer.periodic(const Duration(milliseconds: 900), (t) async {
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

            bool pret = false;
            if (estRechercheRapide) {
              pret = texte.trim().length > 250 || essais >= 3;
            } else {
              final String norm = normaliser(texte);
              final bool aContenuCourse = cible != null &&
                  (norm.contains('r${cible.reunion}c${cible.course}') ||
                      norm.contains(normaliser(cible.hippodrome)) ||
                      norm.contains(normaliser(cible.nomPrix)));
              // Attendre au moins 2 cycles (1,8s) pour laisser le JS injecter les cotes
              pret = (aContenuCourse && essais >= 2 && texte.length > 600) ||
                  essais >= 6;
            }

            if (pret) {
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
        Duration(seconds: estRechercheRapide ? 12 : 18),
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

class _ResultatRecherche {
  const _ResultatRecherche({
    required this.liens,
    required this.numerosDirects,
  });
  final List<String> liens;
  final List<int> numerosDirects;
}

class _ContenuPage {
