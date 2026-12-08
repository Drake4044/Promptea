import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../config.dart';

/// Usuario de la app (de Google, de mail, o el usuario local).
class AppUser {
  const AppUser({
    required this.uid,
    required this.name,
    this.email = '',
    this.photoUrl,
    this.isLocal = false,
    this.emailVerified = true,
    this.usesPassword = false,
  });

  final String uid;
  final String name;
  final String email;
  final String? photoUrl;
  final bool isLocal;

  /// Las cuentas de Google vienen verificadas; las de mail, cuando el
  /// usuario toca el enlace del mail de verificación.
  final bool emailVerified;

  /// Entró con mail y contraseña (no con Google).
  final bool usesPassword;
}

/// Error de login con un mensaje ya listo para mostrar.
class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class AuthService {
  Stream<AppUser?> userChanges();
  Future<void> signInWithGoogle();
  Future<void> signInWithEmail(String email, String password);
  Future<void> signUpWithEmail(String email, String password);
  Future<void> sendPasswordReset(String email);
  Future<void> sendEmailVerification();

  /// Vuelve a leer el usuario (por ejemplo, después de verificar el mail).
  Future<void> reload();
  Future<void> signOut();
}

/// Modo local (web e iOS, mientras no estén configurados en Firebase):
/// siempre hay un usuario y no hace falta iniciar sesión.
class LocalAuthService implements AuthService {
  static const _user = AppUser(uid: 'local', name: 'Modo local', isLocal: true);

  @override
  Stream<AppUser?> userChanges() => Stream.value(_user);
  @override
  Future<void> signInWithGoogle() async {}
  @override
  Future<void> signInWithEmail(String email, String password) async {}
  @override
  Future<void> signUpWithEmail(String email, String password) async {}
  @override
  Future<void> sendPasswordReset(String email) async {}
  @override
  Future<void> sendEmailVerification() async {}
  @override
  Future<void> reload() async {}
  @override
  Future<void> signOut() async {}
}

/// Login con Firebase: Google (selector nativo) o mail y contraseña.
class FirebaseAuthService implements AuthService {
  final _auth = FirebaseAuth.instance;
  static bool _googleReady = false;

  @override
  Stream<AppUser?> userChanges() => _auth.userChanges().map((u) {
        if (u == null) return null;
        final password = u.providerData.any((p) => p.providerId == 'password');
        return AppUser(
          uid: u.uid,
          name: u.displayName ?? '',
          email: u.email ?? '',
          photoUrl: u.photoURL,
          emailVerified: u.emailVerified || !password,
          usesPassword: password,
        );
      });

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
      throw const AuthFailure('Google no devolvió el token de acceso.');
    }
    await _auth.signInWithCredential(
      GoogleAuthProvider.credential(idToken: idToken),
    );
  }

  @override
  Future<void> signInWithEmail(String email, String password) =>
      _guard(() => _auth.signInWithEmailAndPassword(
            email: email.trim(),
            password: password,
          ));

  @override
  Future<void> signUpWithEmail(String email, String password) =>
      _guard(() async {
        final cred = await _auth.createUserWithEmailAndPassword(
          email: email.trim(),
          password: password,
        );
        await cred.user?.sendEmailVerification();
      });

  @override
  Future<void> sendPasswordReset(String email) =>
      _guard(() => _auth.sendPasswordResetEmail(email: email.trim()));

  @override
  Future<void> sendEmailVerification() =>
      _guard(() async => _auth.currentUser?.sendEmailVerification());

  @override
  Future<void> reload() async => _auth.currentUser?.reload();

  @override
  Future<void> signOut() async {
    if (!kIsWeb && _googleReady) {
      await GoogleSignIn.instance.signOut();
    }
    await _auth.signOut();
  }

  /// Traduce los errores de Firebase Auth a mensajes claros.
  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(switch (e.code) {
        'invalid-email' => 'Ese mail no es válido.',
        'user-not-found' ||
        'wrong-password' ||
        'invalid-credential' =>
          'Mail o contraseña incorrectos.',
        'email-already-in-use' =>
          'Ya hay una cuenta con ese mail. Probá entrar o recuperar la '
              'contraseña.',
        'weak-password' => 'La contraseña tiene que tener al menos 6 caracteres.',
        'too-many-requests' =>
          'Demasiados intentos. Esperá unos minutos y probá de nuevo.',
        'network-request-failed' => 'No hay conexión a internet.',
        'operation-not-allowed' =>
          'El ingreso con mail no está activado en Firebase.',
        _ => 'No se pudo completar (${e.code}).',
      });
    }
  }
}

/// Nombres de usuario únicos (se muestran sin @).
///
/// - `usernames/{nombre}` → { uid }: reserva el nombre para un solo usuario.
/// - `users/{uid}` → { username }: el nombre de cada usuario.
class UsernameService {
  UsernameService({FirebaseFirestore? db})
      : _db = db ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  /// 3 a 20 caracteres: letras minúsculas, números, punto o guion bajo.
  static final validPattern = RegExp(r'^[a-z0-9._]{3,20}$');

  /// Devuelve un mensaje de error, o null si el formato está bien.
  static String? validate(String name) {
    final n = name.trim().toLowerCase();
    if (n.length < 3) return 'Mínimo 3 caracteres.';
    if (n.length > 20) return 'Máximo 20 caracteres.';
    if (!validPattern.hasMatch(n)) {
      return 'Solo letras, números, punto y guion bajo (sin espacios).';
    }
    return null;
  }

  /// El nombre de usuario de [uid] (null si todavía no eligió).
  Stream<String?> watch(String uid) => _db
      .collection('users')
      .doc(uid)
      .snapshots()
      .map((d) => d.data()?['username'] as String?);

  /// ¿Está libre? (o ya es de este mismo usuario)
  Future<bool> isAvailable(String name, String uid) async {
    final doc =
        await _db.collection('usernames').doc(name.trim().toLowerCase()).get();
    return !doc.exists || doc.data()?['uid'] == uid;
  }

  /// Reserva el nombre y lo guarda en el perfil, todo junto. Si otra
  /// persona lo tomó un instante antes, lanza [AuthFailure].
  Future<void> claim(String name, String uid) async {
    final n = name.trim().toLowerCase();
    final nameRef = _db.collection('usernames').doc(n);
    final userRef = _db.collection('users').doc(uid);
    try {
      await _db.runTransaction((tx) async {
        final taken = await tx.get(nameRef);
        if (taken.exists && taken.data()?['uid'] != uid) {
          throw const AuthFailure('Ese nombre ya está en uso. Probá otro.');
        }
        tx.set(nameRef, {'uid': uid});
        tx.set(userRef, {'username': n}, SetOptions(merge: true));
      });
    } on FirebaseException catch (e) {
      throw AuthFailure(
        e.code == 'permission-denied'
            ? 'Firebase no dio permiso: revisá que las reglas nuevas de '
                'Firestore estén publicadas.'
            : 'No se pudo guardar el nombre (${e.code}).',
      );
    }
  }
}
