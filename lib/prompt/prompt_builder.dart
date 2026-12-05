import '../models/task_item.dart';

/// Modo de trabajo que se pide en el prompt.
enum PromptMode { solo, juntos }

/// Orden en que las tareas aparecen numeradas en el prompt:
/// primero los cambios y después los errores, respetando el orden recibido.
/// Las tareas generales no se numeran (van al Contexto).
List<TaskItem> promptOrder(List<TaskItem> tasks) {
  final changes = tasks.where((t) => t.kind == TaskKind.change);
  final errors = tasks.where((t) => t.kind == TaskKind.error);
  return [...changes, ...errors];
}

/// Arma el prompt siguiendo la plantilla:
///
/// Modo → Contexto → Cambios → Errores → Detalles → Capturas.
///
/// Las secciones vacías se omiten y la numeración sigue de Cambios a Errores.
String buildPrompt({
  required PromptMode mode,
  required String projectContext,
  required List<TaskItem> generals,
  required List<TaskItem> tasks,
}) {
  final out = <String>[];
  out.add('Modo: ${mode.name}');

  final context = buildContext(projectContext, generals);
  if (context.isNotEmpty) out.add('Contexto: $context');

  final numbered = promptOrder(tasks);
  final changes = <String>[];
  final errors = <String>[];
  final details = <String>[];
  final captures = <String>[];

  for (var i = 0; i < numbered.length; i++) {
    final task = numbered[i];
    final n = i + 1;

    if (task.kind == TaskKind.change) {
      final text = _clean(task.description).isNotEmpty
          ? task.description
          : task.title;
      changes.add(_indentFollowing('$n. ${_clean(text)}'));
    } else {
      errors.add(_errorBlock(n, task));
    }

    final d = _clean(task.details);
    if (d.isNotEmpty) details.add('($n) ${_oneLine(d)}');

    for (final c in task.captures) {
      final cap = _clean(c);
      if (cap.isNotEmpty) captures.add('($n) ${_oneLine(cap)}');
    }
  }

  if (changes.isNotEmpty) {
    out.add('');
    out.add('Cambios:');
    out.addAll(changes);
  }
  if (errors.isNotEmpty) {
    out.add('');
    out.add('Errores:');
    out.addAll(errors);
  }

  out.add('');
  out.add('Detalles: ${details.isEmpty ? 'decidí vos' : details.join('; ')}');
  if (captures.isNotEmpty) out.add('Capturas: ${captures.join('; ')}');

  return out.join('\n');
}

/// Contexto = contexto fijo del proyecto + títulos de las tareas generales.
String buildContext(String projectContext, List<TaskItem> generals) {
  final parts = <String>[];
  final ctx = _clean(projectContext);
  if (ctx.isNotEmpty) parts.add(_stripEndDot(_oneLine(ctx)));
  final names = generals
      .map((g) => _clean(g.title))
      .where((t) => t.isNotEmpty)
      .toList();
  if (names.isNotEmpty) parts.add(names.join(', '));
  return parts.join('. ');
}

String _errorBlock(int n, TaskItem task) {
  final fields = <(String, String)>[
    ('Pasos', _clean(task.steps)),
    ('Pasa', _clean(task.happens)),
    ('Debería', _clean(task.should)),
  ].where((f) => f.$2.isNotEmpty).toList();

  if (fields.isEmpty) return _indentFollowing('$n. ${_clean(task.title)}');

  final lines = <String>[];
  for (var i = 0; i < fields.length; i++) {
    final (label, value) = fields[i];
    final prefix = i == 0 ? '$n. ' : '   ';
    lines.add(_indentFollowing('$prefix$label: $value'));
  }
  return lines.join('\n');
}

/// Las líneas siguientes de un texto de varias líneas quedan con
/// 3 espacios de sangría, como en la plantilla.
String _indentFollowing(String text) {
  final lines = text.split('\n');
  return [
    lines.first,
    ...lines.skip(1).map((l) => '   ${l.trim()}'),
  ].join('\n');
}

String _clean(String s) => s.trim().replaceAll('\r\n', '\n');

String _oneLine(String s) =>
    s.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).join(' ');

String _stripEndDot(String s) => s.endsWith('.') ? s.substring(0, s.length - 1) : s;
