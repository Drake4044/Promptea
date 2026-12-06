// ARCHIVO PROVISORIO.
//
// Este archivo lo reemplaza el comando `flutterfire configure`
// con los datos reales de tu proyecto de Firebase (ver README.md).
// Mientras tanto, la app corre en modo local y no lo usa.

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static bool get isSupported => false;

  static FirebaseOptions get currentPlatform {
    throw UnsupportedError(
      'Firebase todavía no está configurado. Corré `flutterfire configure` '
      '(ver README.md) o dejá useFirebase = false en lib/config.dart.',
    );
  }
}
