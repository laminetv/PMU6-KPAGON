import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

// Service de premier plan : une notification permanente garde l'application active
// en arrière-plan, pour que les lectures programmées continuent.
class ServicePremierPlan {
  ServicePremierPlan._();

  static bool _actif = false;

  static void initialiser() {
    if (!Platform.isAndroid) return;
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'pmu6_kpagon_lectures',
        channelName: 'Lectures des pronostics',
        channelDescription: 'Lectures des courses et des pronostics en arrière-plan',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        autoRunOnBoot: false,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
  }

  // Demande la permission de notification (Android 13 et plus) et l'exemption
  // d'optimisation de batterie. À appeler une fois au démarrage.
  static Future<void> demanderPermissions() async {
    if (!Platform.isAndroid) return;
    final NotificationPermission perm =
        await FlutterForegroundTask.checkNotificationPermission();
    if (perm != NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }
    if (!await FlutterForegroundTask.isIgnoringBatteryOptimizations) {
      await FlutterForegroundTask.requestIgnoreBatteryOptimization();
    }
  }

  // Démarre le service de premier plan (une seule fois)
  static Future<void> demarrer() async {
    if (!Platform.isAndroid || _actif) return;
    if (await FlutterForegroundTask.isRunningService) {
      _actif = true;
      return;
    }
    final ServiceRequestResult r = await FlutterForegroundTask.startService(
      notificationTitle: 'PMU6-KPAGON',
      notificationText: 'Lectures des pronostics en cours',
      callback: null,
    );
    _actif = r is ServiceRequestSuccess;
    if (kDebugMode && !_actif) debugPrint('Service de premier plan non démarré');
  }

  // Arrête le service (appelé à la fermeture volontaire de l'application)
  static Future<void> arreter() async {
    if (!Platform.isAndroid || !_actif) return;
    await FlutterForegroundTask.stopService();
    _actif = false;
  }
}
