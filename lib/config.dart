import 'package:firebase_remote_config/firebase_remote_config.dart';

/// Tunable values (Firebase Remote Config) with safe defaults.
class AppConfig {
  static double maxAccuracyM = 30; // client-side GPS accuracy gate (server hard limit is 50 m)
  static double mlConfidence = 0.6; // ML Kit label confidence threshold

  static Future<void> load() async {
    final rc = FirebaseRemoteConfig.instance;
    await rc.setDefaults({'max_accuracy_m': 30.0, 'ml_confidence': 0.6});
    await rc.setConfigSettings(RemoteConfigSettings(
      fetchTimeout: const Duration(seconds: 10),
      minimumFetchInterval: const Duration(hours: 1),
    ));
    try {
      await rc.fetchAndActivate();
    } catch (_) {
      // Offline or throttled: keep defaults.
    }
    maxAccuracyM = rc.getDouble('max_accuracy_m');
    mlConfidence = rc.getDouble('ml_confidence');
  }
}
