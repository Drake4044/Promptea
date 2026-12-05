import '../models/task_item.dart';
import 'prompt_builder.dart';

/// Un aviso del medidor de calidad.
class QualityWarning {
  const QualityWarning({required this.message, this.taskNumber, this.taskId});

  /// Número de la tarea en el prompt (null = aviso general).
  final int? taskNumber;
  final String? taskId;
  final String message;

  @override
  String toString() =>
      taskNumber == null ? message : 'Tarea $taskNumber: $message';
}

/// Revisa reglas simples (sin IA) para que el prompt quede claro.
/// Usa la misma numeración que [buildPrompt].
List<QualityWarning> checkQuality({
  required String projectContext,
  required List<TaskItem> tasks,
}) {
  final warnings = <QualityWarning>[];

  if (projectContext.trim().isEmpty) {
    warnings.add(const QualityWarning(
      message: 'Agregá el contexto del proyecto.',
    ));
  }

  final numbered = promptOrder(tasks);
  for (var i = 0; i < numbered.length; i++) {
    final t = numbered[i];
    final n = i + 1;
    void warn(String m) =>
        warnings.add(QualityWarning(message: m, taskNumber: n, taskId: t.id));

    if (t.kind == TaskKind.error) {
      if (t.steps.trim().isEmpty) {
        warn('Faltan los pasos para repetir el error.');
      }
      if (t.happens.trim().isEmpty) {
        warn('Falta "Pasa": contá qué ves.');
      }
    } else if (t.kind == TaskKind.change) {
      final text = t.description.trim().isNotEmpty ? t.description : t.title;
      if (countSentences(text) > 2) {
        warn('¿Son varias ideas? Probá dividir este cambio.');
      }
    }
  }
  return warnings;
}

/// Cuenta oraciones: un . ! o ? seguido de espacio o del final del texto.
/// Si no hay ninguno pero hay texto, cuenta como una oración.
int countSentences(String text) {
  final t = text.trim();
  if (t.isEmpty) return 0;
  final count = RegExp(r'[.!?]+(\s|$)').allMatches(t).length;
  return count == 0 ? 1 : count;
}
