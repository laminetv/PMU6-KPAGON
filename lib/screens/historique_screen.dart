import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_theme.dart';

class HistoriqueScreen extends StatefulWidget {
  const HistoriqueScreen({super.key});

  @override
  State<HistoriqueScreen> createState() => _HistoriqueScreenState();
}

class _HistoriqueScreenState extends State<HistoriqueScreen> {
  List<Map<String, dynamic>> _courses = [];
  bool _charge = false;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  int _minutes(dynamic heure) {
    final RegExpMatch? m =
        RegExp(r'(\d{1,2})h(\d{2})').firstMatch(heure?.toString() ?? '');
    if (m == null) return 0;
    return int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
  }

  Future<void> _charger() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? brut = prefs.getString('historique_v1');
    final List<Map<String, dynamic>> liste = [];
    if (brut != null) {
      try {
        for (final dynamic e in jsonDecode(brut) as List<dynamic>) {
          liste.add(Map<String, dynamic>.from(e as Map));
        }
      } catch (_) {}
    }
    liste.sort((a, b) {
      final int parJour =
          (b['jour'] as String? ?? '').compareTo(a['jour'] as String? ?? '');
      if (parJour != 0) return parJour;
      return _minutes(b['heure']).compareTo(_minutes(a['heure']));
    });
    if (!mounted) return;
    setState(() {
      _courses = liste;
      _charge = true;
    });
  }

  // Groupes séparés par « | », numéros d'un groupe séparés par « · »
  String _lots(Map<String, dynamic> lignes, String cle) {
    final List<dynamic> groupes = (lignes[cle] as List<dynamic>?) ?? const [];
    final String texte = groupes
        .map((g) => (g as List<dynamic>).join('·'))
        .where((s) => s.isNotEmpty)
        .join('|');
    return texte.isEmpty ? '—' : texte;
  }

  String _dateCourte(String jour) {
    final DateTime? d = DateTime.tryParse(jour);
    if (d == null) return jour;
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
  }

  String _numeroCourse(String reference) {
    final RegExpMatch? m = RegExp(r'C(\d+)').firstMatch(reference);
    return m == null ? '—' : 'C${m.group(1)}';
  }

  // Une ligne réduite à la largeur de l'écran : aucun texte ne dépasse
  Widget _texteAjuste(String texte, {required double taille, bool gras = false, Color? couleur}) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        texte,
        maxLines: 1,
        style: TextStyle(
          color: couleur ?? AppColors.texte,
          fontSize: taille,
          fontWeight: gras ? FontWeight.bold : FontWeight.normal,
          height: 1.2,
        ),
      ),
    );
  }

  Widget _bloc(Map<String, dynamic> c) {
    final List<dynamic> arr = (c['arrivee'] as List<dynamic>?) ?? const [];
    final Map<String, dynamic> lignes =
        Map<String, dynamic>.from((c['lignes'] as Map?) ?? {});
    final String arrivee = arr.isEmpty ? '—' : arr.join('-');
    final String jour = c['jour']?.toString() ?? '';
    final String reference = c['reference']?.toString() ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.bordure),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _texteAjuste(
            '${_dateCourte(jour)} · ${_numeroCourse(reference)} · ${c['heure'] ?? ''}',
            taille: 11,
            gras: true,
          ),
          _texteAjuste('Arr. $arrivee', taille: 10, gras: true),
          _texteAjuste('DM ${_lots(lignes, 'DM')}', taille: 10),
          _texteAjuste('H1 ${_lots(lignes, 'H1')}', taille: 10),
          _texteAjuste('H2 ${_lots(lignes, 'H2')}', taille: 10),
          _texteAjuste('H3 ${_lots(lignes, 'H3')}', taille: 10),
          _texteAjuste('O·T ${_lots(lignes, 'TOCA')}', taille: 10),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.fond,
      appBar: AppBar(
        backgroundColor: AppColors.fond,
        foregroundColor: AppColors.texte,
        elevation: 0,
        title: const Text('Historique des courses'),
      ),
      body: SafeArea(
        child: !_charge
            ? const SizedBox.shrink()
            : _courses.isEmpty
                ? const Center(
                    child: Text(
                      'Aucune course enregistrée',
                      style: TextStyle(color: AppColors.texteSecondaire),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(8),
                    children: [for (final c in _courses) _bloc(c)],
                  ),
      ),
    );
  }
}
