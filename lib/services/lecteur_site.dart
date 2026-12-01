// Modèle commun à tous les sites : chaque site a son propre lecteur

class InfoCourse {
  final String reference; // exemple : R1C1
  final String hippodrome;
  final String nom;
  final String heure;
  final String discipline;
  final String distance;
  final String partants;
  final List<int> arrivee; // vide tant que le résultat n'est pas publié

  const InfoCourse({
    required this.reference,
    required this.hippodrome,
    required this.nom,
    required this.heure,
    required this.discipline,
    required this.distance,
    required this.partants,
    this.arrivee = const [],
  });

  bool get terminee => arrivee.isNotEmpty;

  // Complète les informations déjà connues avec une nouvelle lecture :
  // ce qui était connu avant le départ (distance, partants) est conservé
  InfoCourse fusionner(InfoCourse n) {
    if (reference.isNotEmpty &&
        n.reference.isNotEmpty &&
        reference != n.reference) {
      return n; // une autre course a pris la place
    }
    String garde(String ancien, String nouveau) =>
        nouveau.isEmpty ? ancien : nouveau;

    return InfoCourse(
      reference: garde(reference, n.reference),
      hippodrome: garde(hippodrome, n.hippodrome),
      nom: garde(nom, n.nom),
      heure: heure.isEmpty ? n.heure : heure, // l'heure prévue reste
      discipline: garde(discipline, n.discipline),
      distance: garde(distance, n.distance),
      partants: garde(partants, n.partants),
      arrivee: n.arrivee.isNotEmpty ? n.arrivee : arrivee,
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

// Date du jour écrite en français, par exemple : lundi 30 novembre 2026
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
