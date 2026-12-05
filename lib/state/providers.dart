import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config.dart';
import '../data/app_store.dart';
import '../data/auth_service.dart';
import '../data/firestore_store.dart';
import '../data/local_store.dart';
import '../models/project.dart';
import '../models/task_item.dart';

/// Login: Google + Firebase, o modo local según lib/config.dart.
final authServiceProvider = Provider<AuthService>(
  (ref) => useFirebase ? FirebaseAuthService() : LocalAuthService(),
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

/// Proyecto abierto en la pantalla principal.
class SelectedProject extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? id) => state = id;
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
