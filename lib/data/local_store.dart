import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/project.dart';
import '../models/task_item.dart';
import 'app_store.dart';

/// Guarda todo en el dispositivo como JSON (modo local, sin login).
class LocalStore implements AppStore {
  LocalStore() {
    _ready = _load();
  }

  static const _projectsKey = 'promptea.projects';
  static const _tasksKey = 'promptea.tasks';

  late final Future<void> _ready;
  final _changes = StreamController<void>.broadcast();
  final Map<String, Project> _projects = {};
  final Map<String, TaskItem> _tasks = {};

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final p = prefs.getString(_projectsKey);
    final t = prefs.getString(_tasksKey);
    if (p != null) {
      final map = jsonDecode(p) as Map<String, dynamic>;
      map.forEach((id, value) {
        _projects[id] = Project.fromMap(id, value as Map<String, dynamic>);
      });
    }
    if (t != null) {
      final map = jsonDecode(t) as Map<String, dynamic>;
      map.forEach((id, value) {
        _tasks[id] = TaskItem.fromMap(id, value as Map<String, dynamic>);
      });
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _projectsKey,
      jsonEncode({for (final p in _projects.values) p.id: p.toMap()}),
    );
    await prefs.setString(
      _tasksKey,
      jsonEncode({for (final t in _tasks.values) t.id: t.toMap()}),
    );
    _changes.add(null);
  }

  /// Todo lo guardado en el dispositivo (para pasarlo a la nube).
  Future<(List<Project>, List<TaskItem>)> readAll() async {
    await _ready;
    return (_projectList(), _tasks.values.toList());
  }

  List<Project> _projectList() =>
      _projects.values.toList()..sort((a, b) => a.order.compareTo(b.order));

  List<TaskItem> _taskList(String projectId) =>
      _tasks.values.where((t) => t.projectId == projectId).toList();

  @override
  Stream<List<Project>> watchProjects() async* {
    await _ready;
    yield _projectList();
    yield* _changes.stream.map((_) => _projectList());
  }

  @override
  Stream<List<TaskItem>> watchTasks(String projectId) async* {
    await _ready;
    yield _taskList(projectId);
    yield* _changes.stream.map((_) => _taskList(projectId));
  }

  @override
  Future<void> saveProject(Project project) async {
    await _ready;
    _projects[project.id] = project;
    await _persist();
  }

  @override
  Future<void> deleteProject(String projectId) async {
    await _ready;
    _projects.remove(projectId);
    _tasks.removeWhere((_, t) => t.projectId == projectId);
    await _persist();
  }

  @override
  Future<void> reorderProjects(List<String> idsInOrder) async {
    await _ready;
    for (var i = 0; i < idsInOrder.length; i++) {
      final p = _projects[idsInOrder[i]];
      if (p != null) _projects[p.id] = p.copyWith(order: i);
    }
    await _persist();
  }

  @override
  Future<void> saveTask(TaskItem task) async {
    await _ready;
    _tasks[task.id] = task;
    await _persist();
  }

  @override
  Future<void> deleteTask(TaskItem task) async {
    await _ready;
    _tasks.remove(task.id);
    if (task.isGeneral) _tasks.removeWhere((_, t) => t.parentId == task.id);
    await _persist();
  }

  @override
  Future<void> reorderTasks(String projectId, List<String> idsInOrder) async {
    await _ready;
    for (var i = 0; i < idsInOrder.length; i++) {
      final t = _tasks[idsInOrder[i]];
      if (t != null) _tasks[t.id] = t.copyWith(order: i);
    }
    await _persist();
  }

  @override
  Future<void> markSent(String projectId, List<String> taskIds) async {
    await _ready;
    for (final id in taskIds) {
      final t = _tasks[id];
      if (t != null) _tasks[id] = t.copyWith(sent: true);
    }
    await _persist();
  }
}
