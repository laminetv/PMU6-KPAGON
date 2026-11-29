import 'package:flutter/material.dart';
import 'screens/accueil_screen.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const PronosticsApp());
}

class PronosticsApp extends StatelessWidget {
  const PronosticsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'PMU6-KPAGON',
      theme: AppTheme.sombre,
      home: const AccueilScreen(),
    );
  }
}
