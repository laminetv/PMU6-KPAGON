class InfoCourse {
  final String reference;
  final String hippodrome;
  final String nom;
  final String heure;
  final String discipline;
  final String distance;
  final String partants;
  final List<int> arrivee;
  // Numéros annoncés non-partants ou disqualifiés : exclus de toutes les listes à venir
  final List<int> nonPartants;

  const InfoCourse({
    required this.reference,
    required this.hippodrome,
    required this.nom,
    required this.heure,
    required this.discipline,
    required this.distance,
    required this.partants,
    this.arrivee = const [],
    this.nonPartants = const [],
  });

  bool get terminee => arrivee.isNotEmpty;

  InfoCourse fusionner(InfoCourse n) {
    if (reference.isNotEmpty &&
        n.reference.isNotEmpty &&
        reference != n.reference) {
      return n;
    }
    String garde(String ancien, String nouveau) =>
        nouveau.isEmpty ? ancien : nouveau;

    final Set<int> exclus = {...nonPartants, ...n.nonPartants};

    return InfoCourse(
      reference: garde(reference, n.reference),
      hippodrome: garde(hippodrome, n.hippodrome),
      nom: garde(nom, n.nom),
      heure: garde(heure, n.heure),
      discipline: garde(discipline, n.discipline),
      distance: garde(distance, n.distance),
      partants: garde(partants, n.partants),
      arrivee: n.arrivee.isNotEmpty ? n.arrivee : arrivee,
      nonPartants: exclus.toList()..sort(),
    );
  }
}

class InfosJour {
  final InfoCourse? course1;
  final InfoCourse? course2;

  const InfosJour({required this.course1, required this.course2});

  bool get complet => course1 != null && course2 != null;

  InfosJour fusionner(InfosJour n) {
    return InfosJour(
      course1: _fusion(course1, n.course1),
      course2: _fusion(course2, n.course2),
    );
  }

  static InfoCourse? _fusion(InfoCourse? a, InfoCourse? b) {
    if (a == null) return b;
    if (b == null) return a;
    return a.fusionner(b);
  }
}

abstract class LecteurSite {
  String get nom;
  Future<InfosJour> lire();
}

String dateDuJour([DateTime? date]) {
  final DateTime n = date ?? DateTime.now();
  const jours = [
    'lundi',
    'mardi',
    'mercredi',
    'jeudi',
    'vendredi',
    'samedi',
    'dimanche',
  ];
  const mois = [
    'janvier',
    'février',
    'mars',
    'avril',
    'mai',
    'juin',
    'juillet',
    'août',
    'septembre',
    'octobre',
    'novembre',
    'décembre',
  ];
  return '${jours[n.weekday - 1]} ${n.day} ${mois[n.month - 1]} ${n.year}';
}
