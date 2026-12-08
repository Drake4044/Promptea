import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../data/app_store.dart';
import '../data/auth_service.dart';
import '../data/firestore_store.dart';
import '../data/local_store.dart';
import '../models/project.dart';
import '../models/task_item.dart';
import '../ui/widgets.dart' show EntryStyle;

/// Login: Google + Firebase, o modo local según lib/config.dart.
final authServiceProvider = Provider<AuthService>(
  (ref) => firebaseEnabled ? FirebaseAuthService() : LocalAuthService(),
);

final userProvider = StreamProvider<AppUser?>(
  (ref) => ref.watch(authServiceProvider).userChanges(),
);

/// Dónde se guardan los datos del usuario actual (null = sin sesión).
final storeProvider = Provider<AppStore?>((ref) {
  final user = ref.watch(userProvider).value;
  if (user == null) return null;
  if (user.isLocal) return LocalStore();
  return FirestoreStore(user.uid);
});

final projectsProvider = StreamProvider<List<Project>>((ref) {
  final store = ref.watch(storeProvider);
  if (store == null) return Stream.value(const []);
  return store.watchProjects();
});

final tasksProvider =
    StreamProvider.family<List<TaskItem>, String>((ref, projectId) {
  final store = ref.watch(storeProvider);
  if (store == null) return Stream.value(const []);
  return store.watchTasks(projectId);
});

/// Proyecto abierto en la pantalla principal. Se recuerda en el
/// dispositivo (por usuario), así al volver a abrir la app aparece
/// el último proyecto en el que estabas trabajando.
class SelectedProject extends Notifier<String?> {
  String _key(String uid) => 'promptea.lastProject.$uid';
  String? _uid;

  @override
  String? build() {
    _uid = ref.watch(userProvider).value?.uid;
    final uid = _uid;
    if (uid != null) {
      Future(() async {
        final prefs = await SharedPreferences.getInstance();
        final saved = prefs.getString(_key(uid));
        if (ref.mounted && state == null && saved != null) state = saved;
      });
    }
    return null;
  }

  void select(String? id) {
    state = id;
    final uid = _uid;
    if (uid == null) return;
    SharedPreferences.getInstance().then((prefs) {
      id == null ? prefs.remove(_key(uid)) : prefs.setString(_key(uid), id);
    });
  }
}

final selectedProjectIdProvider =
    NotifierProvider<SelectedProject, String?>(SelectedProject.new);

/// El proyecto abierto: el elegido o, si no hay, el primero.
final currentProjectProvider = Provider<Project?>((ref) {
  final projects = ref.watch(projectsProvider).value ?? const <Project>[];
  if (projects.isEmpty) return null;
  final id = ref.watch(selectedProjectIdProvider);
  for (final p in projects) {
    if (p.id == id) return p;
  }
  return projects.first;
});

/// Animación con la que entran las tareas. Se guarda en el dispositivo
/// y se cambia desde el menú lateral, para comparar estilos.
class ListAnimation extends Notifier<EntryStyle> {
  static const _key = 'promptea.listAnimation';

  @override
  EntryStyle build() {
    Future(() async {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_key);
      final style = EntryStyle.values.where((s) => s.name == saved);
      if (ref.mounted && style.isNotEmpty) state = style.first;
    });
    return EntryStyle.slideLeft;
  }

  void set(EntryStyle style) {
    state = style;
    SharedPreferences.getInstance().then((p) => p.setString(_key, style.name));
  }
}

final listAnimationProvider =
    NotifierProvider<ListAnimation, EntryStyle>(ListAnimation.new);

/// Nombre de usuario del usuario actual (null = todavía no eligió).
/// En modo local no hace falta: devuelve 'local'.
final usernameProvider = StreamProvider<String?>((ref) {
  final user = ref.watch(userProvider).value;
  if (user == null) return Stream.value(null);
  if (user.isLocal) return Stream.value('local');
  return UsernameService().watch(user.uid);
});
