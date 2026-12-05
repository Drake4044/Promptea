/// Configuración general de Promptea.
///
/// Mientras [useFirebase] sea `false`, la app funciona en **modo local**:
/// no pide login y guarda todo en el dispositivo (o en el navegador).
///
/// Cuando termines de configurar Firebase (ver README.md, paso 3),
/// cambialo a `true` para activar el login con Google y la nube.
const bool useFirebase = false;

/// Solo para Android: el "Web client ID" de tu proyecto de Firebase
/// (Authentication → Sign-in method → Google → Web SDK configuration).
/// Dejalo vacío; completalo solo si al iniciar sesión aparece un error
/// que pide `serverClientId`.
const String googleServerClientId = '';
