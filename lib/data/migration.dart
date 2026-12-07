import 'package:shared_preferences/shared_preferences.dart';

import 'app_store.dart';
import 'firestore_store.dart';
import 'local_store.dart';

/// La primera vez que entrás con Google, sube a tu cuenta los proyectos y
/// tareas que habías cargado en modo local. Los datos del celular no se
/// borran (quedan como respaldo).
///
/// Solo se marca como hecho cuando la nube CONFIRMA que guardó todo. Si
/// falla (reglas de Firestore, sin conexión), lanza el error y se vuelve
/// a intentar la próxima vez que abras la app. Devuelve cuántos proyectos
/// subió.
Future<int> migrateLocalToCloud(AppStore cloud, String uid) async {
  final prefs = await SharedPreferences.getInstance();
  // v2: la versión anterior marcaba "hecho" aunque la nube lo rechazara.
  final flag = 'promptea.migrated.v2.$uid';
  if (prefs.getBool(flag) ?? false) return 0;

  final (projects, tasks) = await LocalStore().readAll();
  if (projects.isEmpty && tasks.isEmpty) {
    await prefs.setBool(flag, true);
    return 0;
  }

  if (cloud is FirestoreStore) {
    await cloud.importAll(projects, tasks);
  } else {
    for (final p in projects) {
      await cloud.saveProject(p);
    }
    for (final t in tasks) {
      await cloud.saveTask(t);
    }
  }
  await prefs.setBool(flag, true);
  return projects.length;
}
