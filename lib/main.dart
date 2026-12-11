import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'config.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  const useEmulator = bool.fromEnvironment('USE_EMULATOR');
const emuHost = String.fromEnvironment('EMU_HOST', defaultValue: '10.0.2.2');
if (useEmulator) {
  FirebaseAuth.instance.useAuthEmulator(emuHost, 9099);
  FirebaseFirestore.instance.useFirestoreEmulator(emuHost, 8080);
  FirebaseFunctions.instance.useFunctionsEmulator(emuHost, 5001);
}
  if (!kIsWeb) {
    FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
  }
  await AppConfig.load();
  runApp(const ArQuestApp());
}
