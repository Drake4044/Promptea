import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../config.dart';

/// Usuario de la app (de Google, o el usuario local del modo sin login).
class AppUser {
  const AppUser({
    required this.uid,
    required this.name,
    this.email = '',
    this.photoUrl,
    this.isLocal = false,
  });

  final String uid;
  final String name;
  final String email;
  final String? photoUrl;
  final bool isLocal;
}

abstract class AuthService {
  Stream<AppUser?> userChanges();
  Future<void> signInWithGoogle();
  Future<void> signOut();
}

/// Modo local: siempre hay un usuario y no hace falta iniciar sesión.
class LocalAuthService implements AuthService {
  static const _user = AppUser(uid: 'local', name: 'Modo local', isLocal: true);

  @override
  Stream<AppUser?> userChanges() => Stream.value(_user);

  @override
  Future<void> signInWithGoogle() async {}

  @override
  Future<void> signOut() async {}
}

/// Login con Google y Firebase.
/// - Web: ventana emergente de Google que maneja Firebase.
/// - Android/iOS: selector nativo de cuentas (paquete google_sign_in).
class FirebaseAuthService implements AuthService {
  final _auth = FirebaseAuth.instance;
  static bool _googleReady = false;

  @override
  Stream<AppUser?> userChanges() => _auth.authStateChanges().map(
        (u) => u == null
            ? null
            : AppUser(
                uid: u.uid,
                name: u.displayName ?? 'Sin nombre',
                email: u.email ?? '',
                photoUrl: u.photoURL,
              ),
      );

  @override
  Future<void> signInWithGoogle() async {
    if (kIsWeb) {
      await _auth.signInWithPopup(GoogleAuthProvider());
      return;
    }

    final google = GoogleSignIn.instance;
    if (!_googleReady) {
      await google.initialize(
        serverClientId:
            googleServerClientId.isEmpty ? null : googleServerClientId,
      );
      _googleReady = true;
    }

    final GoogleSignInAccount? account;
    try {
      account = await google.authenticate();
    } on GoogleSignInException catch (e) {
      // Cerrar el selector de cuentas no es un error: no se muestra nada.
      if (e.code == GoogleSignInExceptionCode.canceled) return;
      rethrow;
    }
    if (account == null) return;
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw Exception('Google no devolvió el token de acceso.');
    }
    await _auth.signInWithCredential(
      GoogleAuthProvider.credential(idToken: idToken),
    );
  }

  @override
  Future<void> signOut() async {
    if (!kIsWeb && _googleReady) {
      await GoogleSignIn.instance.signOut();
    }
    await _auth.signOut();
  }
}
