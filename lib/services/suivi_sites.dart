  // Somme des rangs de chaque numéro chez les sites qui le citent (1 = en tête).
  // Plus la somme est petite, plus le numéro est en tête des pronostics.
  Map<int, int> rangs(int n) {
    final Map<int, int> resultat = {};
    for (final _EtatLecture e in _etats.values) {
      final List<int> liste = _liste(e, n);
      if (liste.length < nombreNumeros) continue;
      for (int i = 0; i < liste.length; i++) {
        resultat[liste[i]] = (resultat[liste[i]] ?? 0) + i + 1;
      }
    }
    return resultat;
  }

  // Ordre d'importance : nombre de sites, puis somme des rangs (plus petite = mieux)
  List<int> classement(int n) {
    final Map<int, int> c = comptes(n);
    final Map<int, int> r = rangs(n);
    return c.keys.toList()
      ..sort((a, b) {
        final int parCompte = c[b]!.compareTo(c[a]!);
        if (parCompte != 0) return parCompte;
        final int parRang = (r[a] ?? 0).compareTo(r[b] ?? 0);
        return parRang != 0 ? parRang : a.compareTo(b);
      });
  }
