# Promptea

App de tareas por proyecto que convierte tus tareas en prompts listos para pegar en Claude, siguiendo tu plantilla:

```
Modo → Contexto → Cambios → Errores → Detalles → Capturas
```

Hecha con **Flutter + Dart**, **Riverpod** y **Firebase** (login con Google + Firestore). Corre en Android y web; el código queda listo para iOS.

## Qué hace

- **Menú lateral de proyectos**: se abre con ☰ o deslizando desde el borde izquierdo. Crear, editar, borrar y reordenar (arrastrando el ícono ⋮⋮).
- **Tareas generales** (agrupan subtareas) y **puntuales** (Cambio o Error).
- Mantener apretado para **reordenar**, deslizar a la derecha para **completar** y a la izquierda para **borrar** (con "Deshacer").
- **Editor con ejemplos** en cada campo y **vista previa en vivo** del prompt.
- **¿Qué sigo?**: te lleva a la próxima tarea pendiente.
- **Generador**: elegís tareas y modo, ves el **medidor de calidad** y copiás el prompt con un toque.
- **Contexto fijo por proyecto** que se suma solo a cada prompt.
- **Tutorial guiado** la primera vez (se repite desde el menú).
- **Sin internet**: guarda en el dispositivo y sincroniza al volver la conexión.

## 1. Preparar tu Windows (una sola vez)

1. Instalá **Git**: https://git-scm.com/download/win
2. Instalá **Flutter** siguiendo la guía oficial para Windows → Android: https://docs.flutter.dev/get-started/install/windows/mobile
3. Instalá **Android Studio** (lo pide la guía) y, adentro, el **Android SDK** y un emulador.
4. Instalá **VS Code** con la extensión **Flutter**.
5. En una terminal nueva corré:
   ```
   flutter doctor
   ```
   Tienen que aparecer con ✓: Flutter, Android toolchain, Chrome y VS Code. (Xcode no aplica en Windows.) Si `flutter doctor` pide aceptar licencias: `flutter doctor --android-licenses`.

## 2. Correr la app en modo local (sin Firebase)

En la carpeta del proyecto:

```
flutter create --org com.martincastro --project-name promptea --platforms android,ios,web .
flutter pub get
flutter test
flutter run -d chrome
```

- El primer comando crea las carpetas `android`, `ios` y `web` **sin tocar** tu código de `lib/`.
- `flutter test` corre los tests del generador de prompts.
- Con `useFirebase = false` (en `lib/config.dart`) la app abre directo, sin login, y guarda todo en el navegador o el celular.

Para probarla en tu celular Android: activá **Opciones de desarrollador → Depuración USB**, conectalo y corré `flutter run`.

## 3. Activar el login con Google y la nube (Firebase)

1. Entrá a https://console.firebase.google.com y creá un proyecto (por ejemplo "promptea").
2. **Authentication → Sign-in method → Google → Habilitar.**
3. **Firestore Database → Crear base de datos** (modo producción).
4. En **Firestore → Reglas**, pegá el contenido de `firestore.rules` y publicá.
5. Instalá las herramientas (necesitás Node.js: https://nodejs.org):
   ```
   npm install -g firebase-tools
   firebase login
   dart pub global activate flutterfire_cli
   ```
6. En la carpeta del proyecto:
   ```
   flutterfire configure --platforms=android,ios,web
   ```
   Elegí tu proyecto. Esto **reemplaza** `lib/firebase_options.dart` con tus datos.
7. **Huella de Android (para el login en el celular):**
   ```
   cd android
   ./gradlew signingReport
   ```
   Copiá el `SHA1` de la variante `debug` y agregalo en Firebase → Configuración del proyecto → tu app Android → **Agregar huella digital**. Después volvé a correr `flutterfire configure` para actualizar `google-services.json`.
8. En `lib/config.dart` cambiá `useFirebase` a `true`.
9. Corré `flutter run -d chrome` o `flutter run` (celular). Ahora aparece "Continuar con Google".

Si en Android el login muestra un error que pide `serverClientId`: copiá el **Web client ID** de Firebase (Authentication → Sign-in method → Google → Web SDK configuration) en `googleServerClientId` dentro de `lib/config.dart`.

## 4. Generar el instalable de Android

```
flutter build apk
```

El archivo queda en `build/app/outputs/flutter-apk/app-release.apk`. Pasalo al celular e instalalo.

## Estructura

```
lib/
  main.dart, app.dart        arranque y login/app
  config.dart                modo local o Firebase
  theme/app_theme.dart       colores (negro, azules, dorado) y duraciones
  models/                    Project y TaskItem
  prompt/                    generador, medidor de calidad, "¿Qué sigo?"
  data/                      guardado local, Firestore y login con Google
  state/providers.dart       estado con Riverpod
  ui/                        pantallas, menú lateral, tutorial y animaciones
test/                        tests de la lógica del prompt
docs/                        plan de implementación
```

## Pendiente para la versión 2

- Historial de prompts generados.
- Dictado por voz para cargar tareas.
- Aviso de prompt muy largo.
- Pulir el prompt con IA, solo si hay una forma gratis.
