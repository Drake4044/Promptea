import 'package:shared_preferences/shared_preferences.dart';

import 'app_store.dart';
import 'local_store.dart';

/// La primera vez que entrás con Google, sube a tu cuenta los proyectos y
/// tareas que habías cargado en modo local. Se hace una sola vez por cuenta
/// y los datos del celular no se borran (quedan como respaldo).
/// Devuelve cuántos proyectos subió.
Future<int> migrateLocalToCloud(AppStore cloud, String uid) async {
  final prefs = await SharedPreferences.getInstance();
  final flag = 'promptea.migrated.$uid';
  if (prefs.getBool(flag) ?? false) return 0;

  final (projects, tasks) = await LocalStore().readAll();
  for (final p in projects) {
    await cloud.saveProject(p);
  }
  for (final t in tasks) {
    await cloud.saveTask(t);
  }
  await prefs.setBool(flag, true);
  return projects.length;
}
