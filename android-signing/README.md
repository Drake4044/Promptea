# Clave de firma de prueba

`debug.keystore` firma todos los APK de prueba que compila GitHub Actions.
Al usar siempre la misma clave, Android deja **actualizar** la app sin
desinstalarla.

- Contraseña y alias: los de una clave de depuración estándar
  (`android` / `androiddebugkey`).
- Huella SHA-1 (para Firebase, login con Google en Android):
  `B8:C1:96:5D:59:C0:71:29:EC:03:4A:10:CD:75:0E:BA:CB:7C:28:6F`

Es solo para pruebas personales. Para publicar en Google Play se usa otra
clave, guardada como secreto y nunca en el repositorio.
