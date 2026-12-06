import '../models/task_item.dart';

/// Devuelve la próxima tarea puntual pendiente, recorriendo la lista
/// como se ve en pantalla (subtareas dentro de su general).
/// Los borradores no cuentan. Si no queda nada pendiente, devuelve null.
TaskItem? nextPendingTask(List<TaskItem> all) {
  final byId = {for (final t in all) t.id: t};
  for (final t in orderedTasks(all)) {
    if (!t.isPunctual || t.done || t.draft) continue;
    final parent = t.parentId == null ? null : byId[t.parentId];
    if (parent != null && parent.done) continue;
    return t;
  }
  return null;
}
