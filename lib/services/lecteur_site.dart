// Modèle commun à tous les sites : chaque site a son propre lecteur

class InfoCourse {
  final String reference; // exemple : R1C1
  final String hippodrome;
  final String nom;
  final String heure;
  final String discipline;
  final String distance;
  final String partants;

  const InfoCourse({
    required this.reference,
    required this.hippodrome,
    required this.nom,
    required this.heure,
    required this.discipline,
    required this.distance,
    required this.partants,
  });
}

class InfosJour {
  final InfoCourse? course1;
  final InfoCourse? course2;

  const InfosJour({required this.course1, required this.course2});

  bool get complet => course1 != null && course2 != null;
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
