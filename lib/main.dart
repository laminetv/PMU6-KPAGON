import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/accueil_screen.dart';
import 'screens/ecran_code.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Color(0xFF000000),
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Color(0xFF000000),
    systemNavigationBarDividerColor: Color(0xFF000000),
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarContrastEnforced: false,
  ));
  final bool codeExiste = await CodeAcces.existeCode();
  final bool accueilDirect =
      codeExiste && await CodeAcces.deverrouilleRecemment();
  if (accueilDirect) CodeAcces.deverrouille = true;
  runApp(PronosticsApp(
    modeDepart: codeExiste ? ModeCode.verrou : ModeCode.creation,
    accueilDirect: accueilDirect,
  ));
}

class PronosticsApp extends StatelessWidget {
  const PronosticsApp({
    super.key,
    required this.modeDepart,
    required this.accueilDirect,
  });

  final ModeCode modeDepart;
  final bool accueilDirect;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'PMU6-KPAGON',
      theme: AppTheme.sombre,
      home: accueilDirect
          ? const AccueilScreen()
          : EcranCode(mode: modeDepart),
    );
  }
}
