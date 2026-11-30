import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/accueil_screen.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Barre d'état et barre de navigation sombres, comme le fond
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Color(0xFF000000),
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Color(0xFF000000),
    systemNavigationBarDividerColor: Color(0xFF000000),
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarContrastEnforced: false,
  ));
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
