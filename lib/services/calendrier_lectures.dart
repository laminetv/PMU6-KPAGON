import 'lecteur_site.dart';

// Calcule les heures de lecture à partir de l'heure de départ des courses
class CalendrierLectures {
  // Heure de départ (ex. « 12h55 ») pour le jour donné
  static DateTime? depart(InfoCourse course, DateTime jour) {
    final RegExpMatch? m = RegExp(r'(\d{1,2})h(\d{2})').firstMatch(course.heure);
    if (m == null) return null;
    return DateTime(
      jour.year,
      jour.month,
      jour.day,
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
    );
  }

  // 10 minutes avant H4, H3, H2, H1,
  // puis toutes les 10 minutes à partir de 45 minutes avant le départ
  static List<DateTime> heures(DateTime depart) {
    final List<DateTime> liste = [];
    for (int h = 4; h >= 1; h--) {
      liste.add(depart.subtract(Duration(hours: h, minutes: 10)));
    }
    for (int mn = 45; mn >= 5; mn -= 10) {
      liste.add(depart.subtract(Duration(minutes: mn)));
    }
    return liste;
  }

  // Prochaine lecture prévue pour les deux courses, ou null s'il n'y en a plus
  static DateTime? prochaine(InfosJour infos, DateTime maintenant) {
    final List<DateTime> toutes = [];
    for (final InfoCourse? c in [infos.course1, infos.course2]) {
      if (c == null) continue;
      final DateTime? d = depart(c, maintenant);
      if (d != null) toutes.addAll(heures(d));
    }
    toutes.sort();
    for (final DateTime h in toutes) {
      if (h.isAfter(maintenant)) return h;
    }
    return null;
  }
}
