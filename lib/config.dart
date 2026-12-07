import 'firebase_options.dart';

/// Configuración general de Promptea.
///
/// Con [useFirebase] en `true`, en Android se entra con Google y las
/// tareas se guardan en la nube (Firestore). Con `false`, o en plataformas
/// sin configurar (web, iOS), la app funciona en **modo local**: no pide
/// login y guarda todo en el dispositivo.
const bool useFirebase = true;

/// Solo para Android: el "Web client ID" del proyecto de Firebase
/// (el cliente OAuth de tipo 3 en google-services.json). Google lo usa
/// para entregar el token con el que Firebase reconoce al usuario.
const String googleServerClientId =
    '122917536628-7v4k5j45kqhipk1hmjr89meiqc45uk40.apps.googleusercontent.com';

/// Firebase se usa solo si está activado y configurado para esta plataforma
/// (por ahora Android). En las demás, la app sigue en modo local.
bool get firebaseEnabled => useFirebase && DefaultFirebaseOptions.isSupported;
