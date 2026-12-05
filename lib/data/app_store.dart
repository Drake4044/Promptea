import 'dart:math';

import '../models/project.dart';
import '../models/task_item.dart';

/// Contrato de guardado. Hay dos versiones:
/// - [LocalStore]: guarda en el dispositivo (modo local, sin login).
/// - [FirestoreStore]: guarda en la nube, por usuario.
abstract class AppStore {
  Stream<List<Project>> watchProjects();
  Future<void> saveProject(Project project);

  /// Borra el proyecto y todas sus tareas.
  Future<void> deleteProject(String projectId);

  /// Guarda el nuevo orden: el primer id queda con order 0, etc.
  Future<void> reorderProjects(List<String> idsInOrder);

  Stream<List<TaskItem>> watchTasks(String projectId);
  Future<void> saveTask(TaskItem task);

  /// Si es una tarea general, borra también sus subtareas.
  Future<void> deleteTask(TaskItem task);

  /// Guarda el orden de un grupo de tareas hermanas.
  Future<void> reorderTasks(String projectId, List<String> idsInOrder);

  Future<void> markSent(String projectId, List<String> taskIds);
}

final _random = Random();

/// Id único y ordenable por fecha, sin paquetes extra.
String newId() {
  final time = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final rand = _random.nextInt(0x7fffffff).toRadixString(36).padLeft(7, '0');
  return '$time$rand';
}
