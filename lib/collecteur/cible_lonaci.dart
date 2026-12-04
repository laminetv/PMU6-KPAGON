import '../services/lecteur_site.dart';

class CibleLonaci {
  const CibleLonaci({
    required this.reference,
    required this.reunion,
    required this.course,
    required this.hippodrome,
    required this.nomPrix,
    required this.maxPartants,
    required this.nonPartants,
    required this.date,
  });

  final String reference;
  final int reunion;
  final int course;
  final String hippodrome;
  final String nomPrix;
  final int maxPartants;
  final Set<int> nonPartants;
  final DateTime date;

  factory CibleLonaci.depuisCourse(InfoCourse info, DateTime date) {
    final RegExpMatch? m =
        RegExp(r'R\s*(\d+)\s*C\s*(\d+)', caseSensitive: false)
            .firstMatch(info.reference);
    final int r = m != null ? int.tryParse(m.group(1)!) ?? 1 : 1;
    final int c = m != null ? int.tryParse(m.group(2)!) ?? 1 : 1;
    final int nbPartants = int.tryParse(info.partants.trim()) ?? 20;

    return CibleLonaci(
      reference: 'R${r}C$c',
      reunion: r,
      course: c,
      hippodrome: info.hippodrome.trim(),
      nomPrix: info.nom.trim(),
      maxPartants: nbPartants > 0 ? nbPartants : 20,
      nonPartants: info.nonPartants.toSet(),
      date: date,
    );
  }

  String get dateIso =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  String get dateFr =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

  String get dateLettres {
    const List<String> mois = [
      'janvier', 'février', 'mars', 'avril', 'mai', 'juin',
      'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'
    ];
    return '${date.day} ${mois[date.month - 1]} ${date.year}';
  }

  String get hippodromeSlug => _slugifier(hippodrome);

  String get nomPrixSlug => _slugifier(nomPrix);

  static String _slugifier(String texte) {
    const String avec = 'àâäáãéèêëíìîïóòôöõúùûüçñ';
    const String sans = 'aaaaaeeeeiiiiooooouuuucn';
    final StringBuffer sb = StringBuffer();
    for (final int code in texte.toLowerCase().runes) {
      final String ch = String.fromCharCode(code);
      final int idx = avec.indexOf(ch);
      sb.write(idx >= 0 ? sans[idx] : ch);
    }
    return sb
        .toString()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }
}
