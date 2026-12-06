// Tests de los modelos.
//
// (Este archivo se llama widget_test.dart a propósito: así
// `flutter create .` no genera el test de ejemplo del contador.)

import 'package:flutter_test/flutter_test.dart';
import 'package:promptea/models/project.dart';
import 'package:promptea/models/task_item.dart';

void main() {
  test('TaskItem: ida y vuelta por toMap/fromMap', () {
    const original = TaskItem(
      id: 't1',
      projectId: 'p1',
      parentId: 'g1',
      kind: TaskKind.error,
      title: 'Se pierde el progreso',
      steps: 'abro → vuelvo',
      happens: 'se borra',
      should: 'mantenerlo',
      details: 'rápido',
      captures: ['video 1', 'captura 2'],
      order: 3,
      done: true,
      sent: true,
      draft: true,
    );
    final copy = TaskItem.fromMap('t1', original.toMap());
    expect(copy.toMap(), original.toMap());
    expect(copy.kind, TaskKind.error);
  });

  test('TaskItem: campos faltantes quedan vacíos', () {
    final t = TaskItem.fromMap('x', {'title': 'Algo', 'kind': 'change'});
    expect(t.captures, isEmpty);
    expect(t.details, '');
    expect(t.parentId, isNull);
    expect(t.done, isFalse);
    expect(t.draft, isFalse);
  });

  test('Project: ida y vuelta', () {
    const p = Project(id: 'p', name: 'Pulso', context: 'Android', order: 2);
    final copy = Project.fromMap('p', p.toMap());
    expect(copy.name, 'Pulso');
    expect(copy.context, 'Android');
    expect(copy.order, 2);
  });

  test('orderedTasks: subtareas debajo de su general', () {
    const g = TaskItem(id: 'g', projectId: 'p', kind: TaskKind.general,
        title: 'G', order: 1);
    const a = TaskItem(id: 'a', projectId: 'p', kind: TaskKind.change,
        title: 'A', order: 0);
    const s2 = TaskItem(id: 's2', projectId: 'p', kind: TaskKind.change,
        title: 'S2', parentId: 'g', order: 1);
    const s1 = TaskItem(id: 's1', projectId: 'p', kind: TaskKind.error,
        title: 'S1', parentId: 'g', order: 0);
    expect(orderedTasks([s2, g, s1, a]).map((t) => t.id), ['a', 'g', 's1', 's2']);
  });
}
