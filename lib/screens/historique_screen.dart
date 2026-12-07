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
    liste.sort((a, b) => (b['jour'] as String).compareTo(a['jour'] as String));
    if (!mounted) return;
    setState(() {
      _courses = liste;
      _charge = true;
    });
  }

  String _ligneLots(Map<String, dynamic> lignes, String cle) {
    final List<dynamic> groupes = (lignes[cle] as List<dynamic>?) ?? const [];
    if (groupes.isEmpty) return '—';
    return groupes
        .map((g) => (g as List<dynamic>).join(' '))
        .where((s) => s.isNotEmpty)
        .join(' | ');
  }

  String _dateCourte(String jour) {
    final DateTime? d = DateTime.tryParse(jour);
    if (d == null) return jour;
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
  }

  Widget _bloc(Map<String, dynamic> c) {
    final List<dynamic> arr = (c['arrivee'] as List<dynamic>?) ?? const [];
    final Map<String, dynamic> lignes =
        Map<String, dynamic>.from((c['lignes'] as Map?) ?? {});
    final String arrivee = arr.isEmpty ? '—' : arr.join('-');

    Widget ligne(String libelle, String valeur) => Text(
          '$libelle : $valeur',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: AppColors.texte,
            fontSize: 13,
            height: 1.3,
          ),
        );

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.bordure),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_dateCourte(c['jour'] as String)} · ${c['heure']} · ${c['reference']} · Arr. $arrivee',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.texte,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          ligne('DM', _ligneLots(lignes, 'DM')),
          ligne('H1', _ligneLots(lignes, 'H1')),
          ligne('H2', _ligneLots(lignes, 'H2')),
          ligne('H3', _ligneLots(lignes, 'H3')),
          ligne('Out · Toc', _ligneLots(lignes, 'TOCA')),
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
                    padding: const EdgeInsets.all(12),
                    children: [for (final c in _courses) _bloc(c)],
                  ),
      ),
    );
  }
}
