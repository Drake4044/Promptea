// Datos del proyecto de Firebase "promptea-9b0f5".
//
// Armado a mano a partir de google-services.json (lo mismo que generaría
// `flutterfire configure`). Estos valores identifican el proyecto; no son
// contraseñas: la seguridad la dan las reglas de Firestore.
//
// Por ahora solo está configurado Android. En web e iOS la app sigue en
// modo local hasta que se registren esas apps en Firebase.

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static FirebaseOptions get currentPlatform {
    if (isSupported) return android;
    throw UnsupportedError(
      'Firebase solo está configurado para Android por ahora.',
    );
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyA9YK28xGJI8w-xfx3M2wZ09PqqJME5ioU',
    appId: '1:122917536628:android:9ba7db995c84b6f824a221',
    messagingSenderId: '122917536628',
    projectId: 'promptea-9b0f5',
    storageBucket: 'promptea-9b0f5.firebasestorage.app',
  );
}
