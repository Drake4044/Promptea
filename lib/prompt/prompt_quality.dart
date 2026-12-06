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

  final context = projectContext.trim();
  if (context.isEmpty) {
    warnings.add(const QualityWarning(
      message: 'Agregá el contexto del proyecto.',
    ));
  } else if (context.length < minContextLength) {
    warnings.add(const QualityWarning(
      message: 'El contexto es muy corto: decí qué app es y con qué está hecha.',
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
      final text = _changeText(t);
      if (countSentences(text) > 2) {
        warn('¿Son varias ideas? Probá dividir este cambio.');
      }
      // ¿Habla de lo mismo que un cambio anterior?
      for (var j = 0; j < i; j++) {
        final other = numbered[j];
        if (other.kind != TaskKind.change) continue;
        if (similarity(text, _changeText(other)) >= similarThreshold) {
          warn('Se parece al cambio ${j + 1}: ¿se pueden unir en uno?');
          break;
        }
      }
    }

    // Una posición ("arriba", "a la izquierda"…) sin captura se presta a dudas.
    final position = findPositionWord('${t.title} ${t.description}');
    if (position != null && t.captures.isEmpty) {
      warn('Dice "$position": sumá una captura marcando el lugar.');
    }
  }
  return warnings;
}

/// Largo mínimo del contexto para que sea útil.
const minContextLength = 25;

/// Desde qué parecido (0 a 1) dos cambios se consideran repetidos.
const similarThreshold = 0.4;

String _changeText(TaskItem t) =>
    t.description.trim().isNotEmpty ? t.description : t.title;

const _stopWords = {
  'para', 'como', 'esta', 'este', 'esto', 'pero', 'cuando', 'donde',
  'desde', 'quiero', 'tiene', 'tenga', 'sea', 'muy', 'más', 'mas',
  'todo', 'toda', 'cada', 'entre', 'sobre', 'hasta', 'también', 'tambien',
  'porque', 'pueda', 'poder', 'hacer', 'estar', 'esté', 'sino', 'algo',
  'otra', 'otro',
};

/// Palabras importantes de un texto (4+ letras, sin las muy comunes).
Set<String> keywords(String text) => RegExp(r'[a-záéíóúüñ]{4,}')
    .allMatches(text.toLowerCase())
    .map((m) => m.group(0)!)
    .where((w) => !_stopWords.contains(w))
    .toSet();

/// Parecido entre dos textos: palabras en común / palabras totales (Jaccard).
double similarity(String a, String b) {
  final ka = keywords(a);
  final kb = keywords(b);
  if (ka.isEmpty || kb.isEmpty) return 0;
  final common = ka.intersection(kb).length;
  return common / ka.union(kb).length;
}

final _positionWords = RegExp(
  r'\b(arriba|abajo|izquierda|derecha|al lado|encima|debajo|esquina)\b',
  caseSensitive: false,
);

/// Devuelve la primera palabra de posición del texto, o null.
String? findPositionWord(String text) =>
    _positionWords.firstMatch(text)?.group(1)?.toLowerCase();

/// Cuenta oraciones: un . ! o ? seguido de espacio o del final del texto.
/// Si no hay ninguno pero hay texto, cuenta como una oración.
int countSentences(String text) {
  final t = text.trim();
  if (t.isEmpty) return 0;
  final count = RegExp(r'[.!?]+(\s|$)').allMatches(t).length;
  return count == 0 ? 1 : count;
}
