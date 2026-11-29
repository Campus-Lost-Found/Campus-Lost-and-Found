import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'auth_service.dart';
import '../local_store.dart';

Future<void> initializeFirebaseBackend() async {
  try {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp();
    LocalStore.enableFirebase();
    AuthService.useFirebase();
  } catch (error) {
    debugPrint('Firebase unavailable; using local storage: $error');
    LocalStore.useLocalBackendForTesting();
    AuthService.useLocal();
  }
}
