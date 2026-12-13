import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'app.dart';
import 'config.dart';
import 'firebase_options.dart';
import 'services/notification_service.dart';


Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  const useEmulator = bool.fromEnvironment('USE_EMULATOR');
  const emuHost = String.fromEnvironment(
    'EMU_HOST',
    defaultValue: '10.0.2.2',
  );

  debugPrint('USE_EMULATOR: $useEmulator');
  debugPrint('EMU_HOST: $emuHost');

  if (useEmulator) {
    await FirebaseAuth.instance.useAuthEmulator(
      emuHost,
      9099,
      automaticHostMapping: false,
    );

    FirebaseFirestore.instance.useFirestoreEmulator(
      emuHost,
      8080,
      automaticHostMapping: false,
    );

    FirebaseFunctions.instance.useFunctionsEmulator(
      emuHost,
      5001,
      automaticHostMapping: false,
    );
    await FirebaseStorage.instance.useStorageEmulator(
  emuHost,
  9199,
  automaticHostMapping: false,
);
  }

  if (!kIsWeb) {
    FlutterError.onError =
        FirebaseCrashlytics.instance.recordFlutterFatalError;
  }

  await AppConfig.load();
  await NotificationService.init();
  runApp(const ArQuestApp());
}