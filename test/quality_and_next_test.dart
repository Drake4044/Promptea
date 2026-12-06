import 'package:flutter_test/flutter_test.dart';
import 'package:promptea/models/task_item.dart';
import 'package:promptea/prompt/next_task.dart';
import 'package:promptea/prompt/prompt_quality.dart';

TaskItem t(
  String id,
  TaskKind kind, {
  String? parent,
  int order = 0,
  bool done = false,
  String description = '',
  String steps = '',
  String happens = '',
}) =>
    TaskItem(
      id: id,
      projectId: 'p',
      kind: kind,
      title: id,
      parentId: parent,
      order: order,
      done: done,
      description: description,
      steps: steps,
      happens: happens,
    );

void main() {
  group('checkQuality', () {
    test('error sin Pasa ni Pasos', () {
      final w = checkQuality(
        projectContext: 'Pulso',
        tasks: [t('e', TaskKind.error)],
      );
      expect(w.map((e) => e.message), [
        'Faltan los pasos para repetir el error.',
        'Falta "Pasa": contá qué ves.',
      ]);
      expect(w.first.taskNumber, 1);
    });

    test('cambio con más de 2 oraciones', () {
      final w = checkQuality(
        projectContext: 'Pulso',
        tasks: [t('c', TaskKind.change, description: 'Uno. Dos. Tres.')],
      );
      expect(w.single.message, '¿Son varias ideas? Probá dividir este cambio.');
    });

    test('contexto vacío es un aviso general', () {
      final w = checkQuality(projectContext: ' ', tasks: const []);
      expect(w.single.message, 'Agregá el contexto del proyecto.');
      expect(w.single.taskNumber, isNull);
    });

    test('todo bien: sin avisos', () {
      final w = checkQuality(projectContext: 'Pulso', tasks: [
        t('c', TaskKind.change, description: 'Cambiar el color.'),
        t('e', TaskKind.error, steps: 'a → b', happens: 'se cierra'),
      ]);
      expect(w, isEmpty);
    });
  });

  group('nextPendingTask', () {
    test('la subtarea de la primera general gana', () {
      final all = [
        t('suelta', TaskKind.change, order: 1),
        t('g1', TaskKind.general, order: 0),
        t('sub', TaskKind.error, parent: 'g1', order: 0),
      ];
      expect(nextPendingTask(all)?.id, 'sub');
    });

    test('saltea generales sin pendientes', () {
      final all = [
        t('g1', TaskKind.general, order: 0),
        t('sub', TaskKind.change, parent: 'g1', done: true),
        t('suelta', TaskKind.change, order: 1),
      ];
      expect(nextPendingTask(all)?.id, 'suelta');
    });

    test('saltea borradores', () {
      final all = [
        const TaskItem(id: 'b', projectId: 'p', kind: TaskKind.change,
            title: 'b', order: 0, draft: true),
        t('ok', TaskKind.change, order: 1),
      ];
      expect(nextPendingTask(all)?.id, 'ok');
    });

    test('todo completado: null', () {
      expect(nextPendingTask([t('a', TaskKind.change, done: true)]), isNull);
    });
  });
}
