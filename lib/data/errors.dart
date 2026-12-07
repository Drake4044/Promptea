/// Traduce los errores más comunes de Firebase a un texto entendible.
String friendlyError(Object error) {
  final text = error.toString();
  if (text.contains('permission-denied') ||
      text.contains('PERMISSION_DENIED')) {
    return 'la base de datos no dio permiso: revisá que las reglas de '
        'Firestore estén publicadas';
  }
  if (text.contains('unavailable') || text.contains('TimeoutException')) {
    return 'no hay conexión con la nube';
  }
  if (text.contains('unauthenticated')) {
    return 'la sesión venció: volvé a iniciar sesión';
  }
  return text;
}
