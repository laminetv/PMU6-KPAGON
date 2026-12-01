import 'dart:async';
import 'package:flutter/foundation.dart';
import 'calendrier_lectures.dart';
import 'lecteur_site.dart';
import 'suivi_sites.dart';

// État d'une étape : repère 1 à 4 dans la zone 1
enum EtatEtape { attente, enCours, terminee, echec }

// Lectures :
// 1. à chaque période (H4, H3, H2, H1, puis toutes les 10 minutes à partir
//    de 45 minutes avant le départ), la LONACI puis tous les sites ;
// 2. après l'arrivée, la LONACI toutes les 30 secondes ;
// 3. relance des sites seuls, à la demande.
// Lignes de la grille : H4, H3, H2, H1 figées à leur période ;
// DM (dernière minute) recalculée jusqu'au départ.
class Planificateur extends ChangeNotifier {
  Planificateur(this.lecteur, this.suivi);

  final LecteurSite lecteur;
  final SuiviSites suivi;

  InfosJour? infos;
  bool enCours = false;
  bool lectureLonaci = false;
  String message = '';

  final Map<String, List<List<int>>> _lignes = {};

  // 1 LONACI, 2 Sites, 3 Synthèse, 4 Dernière minute
  final Map<int, EtatEtape> _etapes = {
    1: EtatEtape.attente,
    2: EtatEtape.attente,
    3: EtatEtape.attente,
    4: EtatEtape.attente,
  };
  final Map<int, String> _detail = {
    1: 'Pas encore lue',
    2: 'Pas encore lus',
    3: 'Pas encore faite',
    4: 'Aucune information pour le moment',
  };

  Timer? _minuteurLectures;
  Timer? _minuteurResultat;
  Timer? _minuteurDepart;
  bool _arrete = false;
  String _jour = '';

  List<List<int>> ligne(String cle) => _lignes[cle] ?? const [];

  EtatEtape etape(int n) => _etapes[n] ?? EtatEtape.attente;

  // Texte affiché par l'appui long sur les repères
  String resumeEtapes() {
    const Map<int, String> noms = {
      1: 'LONACI',
      2: 'Sites',
      3: 'Synthèse',
      4: 'Dernière minute',
    };
    return noms.entries
        .map((e) => '${e.key} ${e.value} : ${_detail[e.key] ?? ''}')
        .join('\n');
  }

  void _etape(int n, EtatEtape e, String texte) {
    _etapes[n] = e;
    _detail[n] = texte;
  }

  bool get actualise => lectureLonaci || attendResultat;

  bool get attendResultat {
    final InfosJour? i = infos;
    if (i == null) return false;
    final DateTime maintenant = DateTime.now();
    for (final InfoCourse? c in [i.course1, i.course2]) {
      if (c == null || c.terminee) continue;
      final DateTime? d = CalendrierLectures.depart(c, maintenant);
      if (d == null) continue;
      if (maintenant.isBefore(d)) continue;
      if (maintenant.difference(d) > const Duration(hours: 6)) continue;
      return true;
    }
    return false;
  }

  void demarrer() {
    _cycle();
  }

  Future<void> forcer() => _cycle();

  Future<void> relancerSites() => _cycle(avecLonaci: false);

  Future<void> _cycle({bool avecLonaci = true}) async {
    if (enCours) return;
    enCours = true;
    message = avecLonaci ? 'Lecture en cours…' : 'Lecture des sites…';
    _prevenir();

    bool lonaciOk = true;
    if (avecLonaci) {
      lectureLonaci = true;
      _etape(1, EtatEtape.enCours, 'Lecture en cours…');
      _prevenir();
      lonaciOk = await _lireLonaci();
      lectureLonaci = false;
      final InfosJour? lu = infos;
      final bool trouvees =
          lu != null && (lu.course1 != null || lu.course2 != null);
      if (lonaciOk && trouvees) {
        _etape(1, EtatEtape.terminee, 'Courses trouvées');
      } else {
        _etape(1, EtatEtape.echec,
            lonaciOk ? 'Aucune course trouvée' : 'LONACI non lue');
      }
    }

    final InfosJour? i = infos;
    if (i != null && (i.course1 != null || i.course2 != null)) {
      _etape(2, EtatEtape.enCours, 'Lecture des sites…');
      _prevenir();
      await suivi.lancer(i);
      if (!_arrete) {
        _etape(
          2,
          suivi.nombreLus > 0 ? EtatEtape.terminee : EtatEtape.echec,
          'Sites lus : ${suivi.nombreLus} sur ${suivi.total}',
        );
        _majSynthese(DateTime.now());
      }
    }

    if (avecLonaci) {
      final DateTime suivante = _suivante(lonaciOk);
      _programmer(suivante);
      final String quand =
          '${suivante.hour}h${suivante.minute.toString().padLeft(2, '0')}';
      if (!lonaciOk) {
        message = 'Site non lu, nouvel essai à $quand';
      } else if (infos?.complet == true) {
        message = 'Courses trouvées, prochaine lecture à $quand';
      } else {
        message = 'Courses incomplètes, nouvel essai à $quand';
      }
    } else {
      message = 'Sites relus : ${suivi.nombreLus} sur ${suivi.total}';
    }

    enCours = false;
    _prevenir();
    _programmerDepart();
    _surveillerResultat();
  }

  Future<bool> _lireLonaci() async {
    final String jour = dateDuJour();
    if (jour != _jour) {
      _jour = jour;
      infos = null;
      _lignes.clear();
    }
    try {
      final InfosJour nouveau = await lecteur.lire();
      final InfosJour? ancien = infos;
      infos = ancien == null ? nouveau : ancien.fusionner(nouveau);
      return true;
    } catch (_) {
      return false;
    }
  }

  void _majSynthese(DateTime maintenant) {
    final InfoCourse? c = infos?.course1;
    if (c == null || c.terminee) return;
    final DateTime? d = CalendrierLectures.depart(c, maintenant);
    if (d == null) return;

    final Map<int, int> comptes = suivi.comptes1();
    if (comptes.isEmpty) {
      _etape(3, EtatEtape.echec, 'Pas assez de numéros reçus');
      return;
    }
    final List<int> classement = comptes.keys.toList()
      ..sort((a, b) {
        final int parCompte = comptes[b]!.compareTo(comptes[a]!);
        return parCompte != 0 ? parCompte : a.compareTo(b);
      });

    List<List<int>> bases() => [
          classement.take(1).toList(),
          classement.take(2).toList(),
          classement.take(3).toList(),
        ];

    List<List<int>> sixChevaux() => [
          classement.take(3).toList(),
          classement.skip(3).take(3).toList(),
        ];

    const Map<String, Duration> periodes = {
      'H4': Duration(hours: 4, minutes: 10),
      'H3': Duration(hours: 3, minutes: 10),
      'H2': Duration(hours: 2, minutes: 10),
      'H1': Duration(hours: 1, minutes: 10),
    };
    for (final MapEntry<String, Duration> p in periodes.entries) {
      if (_lignes.containsKey(p.key)) continue;
      if (maintenant.isBefore(d.subtract(p.value))) continue;
      _lignes[p.key] = p.key == 'H1' ? bases() : sixChevaux();
    }

    if (!maintenant.isBefore(d.subtract(const Duration(minutes: 45)))) {
      _lignes['DM'] = bases();
    }

    _etape(3, EtatEtape.terminee,
        'Synthèse faite sur ${suivi.nombreLus} sites');
  }

  DateTime _suivante(bool lonaciOk) {
    final DateTime maintenant = DateTime.now();
    final InfosJour? i = infos;
    if (!lonaciOk ||
        i == null ||
        (i.course1 == null && i.course2 == null) ||
        !i.complet) {
      return maintenant.add(const Duration(minutes: 10));
    }
    final DateTime? prochaine = CalendrierLectures.prochaine(i, maintenant);
    if (prochaine != null) return prochaine;
    return DateTime(maintenant.year, maintenant.month, maintenant.day + 1, 6);
  }

  void _programmer(DateTime quand) {
    _minuteurLectures?.cancel();
    Duration attente = quand.difference(DateTime.now());
    if (attente.isNegative) attente = const Duration(minutes: 1);
    _minuteurLectures = Timer(attente, _surLectureProgrammee);
  }

  void _surLectureProgrammee() {
    if (enCours) {
      _programmer(DateTime.now().add(const Duration(minutes: 1)));
      return;
    }
    _cycle();
  }

  void _surveillerResultat() {
    _minuteurResultat?.cancel();
    if (_arrete || !attendResultat) return;
    _minuteurResultat = Timer(const Duration(seconds: 30), _lireResultat);
  }

  Future<void> _lireResultat() async {
    if (_arrete) return;
    if (enCours) {
      _surveillerResultat();
      return;
    }
    enCours = true;
    lectureLonaci = true;
    _prevenir();
    await _lireLonaci();
    lectureLonaci = false;
    enCours = false;
    _prevenir();
    _programmerDepart();
    _surveillerResultat();
  }

  void _programmerDepart() {
    _minuteurDepart?.cancel();
    final InfosJour? i = infos;
    if (i == null || _arrete) return;
    final DateTime maintenant = DateTime.now();
    DateTime? prochain;
    for (final InfoCourse? c in [i.course1, i.course2]) {
      if (c == null || c.terminee) continue;
      final DateTime? d = CalendrierLectures.depart(c, maintenant);
      if (d == null || !d.isAfter(maintenant)) continue;
      if (prochain == null || d.isBefore(prochain)) prochain = d;
    }
    if (prochain == null) return;
    _minuteurDepart = Timer(prochain.difference(maintenant), () {
      _prevenir();
      _surveillerResultat();
      _programmerDepart();
    });
  }

  void _prevenir() {
    if (!_arrete) notifyListeners();
  }

  @override
  void dispose() {
    _arrete = true;
    _minuteurLectures?.cancel();
    _minuteurResultat?.cancel();
    _minuteurDepart?.cancel();
    super.dispose();
  }
}
