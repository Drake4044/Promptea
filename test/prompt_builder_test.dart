import 'package:flutter_test/flutter_test.dart';
import 'package:promptea/models/task_item.dart';
import 'package:promptea/prompt/prompt_builder.dart';

TaskItem change(String id, String text, {String details = ''}) => TaskItem(
      id: id,
      projectId: 'p',
      kind: TaskKind.change,
      title: text,
      description: text,
      details: details,
    );

TaskItem error(
  String id, {
  String steps = '',
  String happens = '',
  String should = '',
  List<String> captures = const [],
}) =>
    TaskItem(
      id: id,
      projectId: 'p',
      kind: TaskKind.error,
      title: 'Error $id',
      steps: steps,
      happens: happens,
      should: should,
      captures: captures,
    );

void main() {
  test('prompt completo', () {
    final result = buildPrompt(
      mode: PromptMode.juntos,
      projectContext: 'Pulso: Android, Java y WebView',
      generals: [
        const TaskItem(
          id: 'g',
          projectId: 'p',
          kind: TaskKind.general,
          title: 'Pantalla de rutinas',
        ),
      ],
      tasks: [
        error(
          'e',
          steps: 'abro rutina → toco ejercicio → vuelvo atrás',
          happens: 'se pierde el progreso (segundo 0:04)',
          should: 'mantener el progreso',
          captures: ['video que muestra el error'],
        ),
        change(
          'c',
          'Que el botón "Empezar" quede fijo abajo al hacer scroll.',
          details: 'Botón dorado',
        ),
      ],
    );

    expect(result, '''
Modo: juntos
Contexto: Pulso: Android, Java y WebView. Pantalla de rutinas

Cambios:
1. Que el botón "Empezar" quede fijo abajo al hacer scroll.

Errores:
2. Pasos: abro rutina → toco ejercicio → vuelvo atrás
   Pasa: se pierde el progreso (segundo 0:04)
   Debería: mantener el progreso

Detalles: (1) Botón dorado
Capturas: (2) video que muestra el error''');
  });

  test('solo cambios: sin Errores, Detalles "decidí vos" y sin Capturas', () {
    final result = buildPrompt(
      mode: PromptMode.solo,
      projectContext: 'Pulso',
      generals: const [],
      tasks: [change('a', 'Primero.'), change('b', 'Segundo.')],
    );
    expect(result, contains('Cambios:\n1. Primero.\n2. Segundo.'));
    expect(result, isNot(contains('Errores:')));
    expect(result, endsWith('Detalles: decidí vos'));
    expect(result, isNot(contains('Capturas:')));
    expect(result, startsWith('Modo: solo\nContexto: Pulso'));
  });

  test('solo errores: empieza en 1 y sin "Debería" si está vacío', () {
    final result = buildPrompt(
      mode: PromptMode.solo,
      projectContext: '',
      generals: const [],
      tasks: [error('e', steps: 'abro → toco', happens: 'se cierra')],
    );
    expect(result, contains('Errores:\n1. Pasos: abro → toco\n   Pasa: se cierra'));
    expect(result, isNot(contains('Debería')));
    expect(result, isNot(contains('Cambios:')));
    expect(result, isNot(contains('Contexto:')));
  });

  test('texto de varias líneas mantiene la sangría', () {
    final result = buildPrompt(
      mode: PromptMode.solo,
      projectContext: 'X',
      generals: const [],
      tasks: [error('e', steps: 'a → b', happens: 'línea uno\nlínea dos')],
    );
    expect(result, contains('   Pasa: línea uno\n   línea dos'));
  });

  test('sin generales el contexto es solo el del proyecto', () {
    expect(buildContext('Pulso: Android.', const []), 'Pulso: Android');
  });
}
