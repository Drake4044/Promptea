import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/project.dart';
import '../models/task_item.dart';
import 'app_store.dart';

/// Guarda en Firestore, separado por usuario:
/// users/{uid}/projects/{projectId}/tasks/{taskId}
class FirestoreStore implements AppStore {
  FirestoreStore(this.uid, {FirebaseFirestore? db})
      : _db = db ?? FirebaseFirestore.instance;

  final String uid;
  final FirebaseFirestore _db;

  /// Sin internet, Firestore guarda el cambio en el dispositivo al instante,
  /// pero el Future no termina hasta que se sincroniza con la nube.
  /// Por eso no lo esperamos: la pantalla se actualiza igual y la app
  /// nunca se queda "colgada" sin conexión.
  Future<void> _send(Future<void> write) {
    write.catchError((Object e) => debugPrint('Firestore: $e'));
    return Future.value();
  }

  CollectionReference<Map<String, dynamic>> get _projects =>
      _db.collection('users').doc(uid).collection('projects');

  CollectionReference<Map<String, dynamic>> _tasks(String projectId) =>
      _projects.doc(projectId).collection('tasks');

  /// Sube muchos proyectos y tareas juntos y ESPERA la confirmación de la
  /// nube (a diferencia del resto, que no espera). Si Firestore lo rechaza
  /// (por ejemplo, por las reglas) o no hay conexión, lanza un error.
  Future<void> importAll(List<Project> projects, List<TaskItem> tasks) async {
    final writes = <void Function(WriteBatch)>[
      for (final p in projects)
        (b) => b.set(_projects.doc(p.id), p.toMap()),
      for (final t in tasks)
        (b) => b.set(_tasks(t.projectId).doc(t.id), t.toMap()),
    ];
    // Firestore acepta hasta 500 escrituras por lote.
    for (var i = 0; i < writes.length; i += 400) {
      final batch = _db.batch();
      for (final w in writes.skip(i).take(400)) {
        w(batch);
      }
      await batch.commit().timeout(const Duration(seconds: 20));
    }
  }

  @override
  Stream<List<Project>> watchProjects() {
    return _projects.orderBy('order').snapshots().map(
          (snap) => snap.docs
              .map((d) => Project.fromMap(d.id, d.data()))
              .toList(),
        );
  }

  @override
  Future<void> saveProject(Project project) =>
      _send(_projects.doc(project.id).set(project.toMap()));

  @override
  Future<void> deleteProject(String projectId) async {
    final tasks = await _tasks(projectId).get();
    final batch = _db.batch();
    for (final d in tasks.docs) {
      batch.delete(d.reference);
    }
    batch.delete(_projects.doc(projectId));
    await _send(batch.commit());
  }

  @override
  Future<void> reorderProjects(List<String> idsInOrder) async {
    final batch = _db.batch();
    for (var i = 0; i < idsInOrder.length; i++) {
      batch.update(_projects.doc(idsInOrder[i]), {'order': i});
    }
    await _send(batch.commit());
  }

  @override
  Stream<List<TaskItem>> watchTasks(String projectId) {
    return _tasks(projectId).snapshots().map(
          (snap) => snap.docs
              .map((d) => TaskItem.fromMap(d.id, d.data()))
              .toList(),
        );
  }

  @override
  Future<void> saveTask(TaskItem task) =>
      _send(_tasks(task.projectId).doc(task.id).set(task.toMap()));

  @override
  Future<void> deleteTask(TaskItem task) async {
    final batch = _db.batch();
    batch.delete(_tasks(task.projectId).doc(task.id));
    if (task.isGeneral) {
      final children = await _tasks(task.projectId)
          .where('parentId', isEqualTo: task.id)
          .get();
      for (final d in children.docs) {
        batch.delete(d.reference);
      }
    }
    await _send(batch.commit());
  }

  @override
  Future<void> reorderTasks(String projectId, List<String> idsInOrder) async {
    final batch = _db.batch();
    for (var i = 0; i < idsInOrder.length; i++) {
      batch.update(_tasks(projectId).doc(idsInOrder[i]), {'order': i});
    }
    await _send(batch.commit());
  }

  @override
  Future<void> markSent(String projectId, List<String> taskIds) async {
    final batch = _db.batch();
    for (final id in taskIds) {
      batch.update(_tasks(projectId).doc(id), {'sent': true});
    }
    await _send(batch.commit());
  }
}
