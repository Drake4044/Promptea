/// Tipos de tarea:
/// - [general]: agrupa subtareas (ej. "Pantalla de rutinas").
/// - [change]: algo puntual para cambiar o agregar.
/// - [error]: algo que funciona mal.
enum TaskKind { general, change, error }

extension TaskKindLabel on TaskKind {
  String get label => switch (this) {
        TaskKind.general => 'General',
        TaskKind.change => 'Cambio',
        TaskKind.error => 'Error',
      };
}

class TaskItem {
  const TaskItem({
    required this.id,
    required this.projectId,
    required this.kind,
    required this.title,
    this.parentId,
    this.description = '',
    this.steps = '',
    this.happens = '',
    this.should = '',
    this.details = '',
    this.captures = const [],
    this.order = 0,
    this.done = false,
    this.sent = false,
    this.draft = false,
  });

  final String id;
  final String projectId;

  /// Id de la tarea general a la que pertenece (null = tarea suelta).
  final String? parentId;

  final TaskKind kind;
  final String title;

  /// Cambio: la idea en una o dos oraciones.
  final String description;

  /// Error: lo que hacés, separado con →.
  final String steps;

  /// Error: lo que ves (y en qué segundo del video).
  final String happens;

  /// Error: lo que debería pasar (opcional).
  final String should;

  /// Lo que ya decidiste (colores, tiempos, textos).
  final String details;

  /// Qué muestra cada imagen o video.
  final List<String> captures;

  final int order;
  final bool done;

  /// Se usó en un prompt generado.
  final bool sent;

  /// Se empezó a crear y no se terminó. No entra en el generador
  /// ni en "¿Qué sigo?" hasta completarla.
  final bool draft;

  bool get isGeneral => kind == TaskKind.general;
  bool get isPunctual => kind != TaskKind.general;

  TaskItem copyWith({
    String? parentId,
    bool clearParent = false,
    TaskKind? kind,
    String? title,
    String? description,
    String? steps,
    String? happens,
    String? should,
    String? details,
    List<String>? captures,
    int? order,
    bool? done,
    bool? sent,
    bool? draft,
  }) {
    return TaskItem(
      id: id,
      projectId: projectId,
      parentId: clearParent ? null : (parentId ?? this.parentId),
      kind: kind ?? this.kind,
      title: title ?? this.title,
      description: description ?? this.description,
      steps: steps ?? this.steps,
      happens: happens ?? this.happens,
      should: should ?? this.should,
      details: details ?? this.details,
      captures: captures ?? this.captures,
      order: order ?? this.order,
      done: done ?? this.done,
      sent: sent ?? this.sent,
      draft: draft ?? this.draft,
    );
  }

  Map<String, dynamic> toMap() => {
        'projectId': projectId,
        'parentId': parentId,
        'kind': kind.name,
        'title': title,
        'description': description,
        'steps': steps,
        'happens': happens,
        'should': should,
        'details': details,
        'captures': captures,
        'order': order,
        'done': done,
        'sent': sent,
        'draft': draft,
      };

  factory TaskItem.fromMap(String id, Map<String, dynamic> map) {
    final kindName = map['kind'] as String?;
    return TaskItem(
      id: id,
      projectId: (map['projectId'] as String?) ?? '',
      parentId: map['parentId'] as String?,
      kind: TaskKind.values.firstWhere(
        (k) => k.name == kindName,
        orElse: () => TaskKind.change,
      ),
      title: (map['title'] as String?) ?? '',
      description: (map['description'] as String?) ?? '',
      steps: (map['steps'] as String?) ?? '',
      happens: (map['happens'] as String?) ?? '',
      should: (map['should'] as String?) ?? '',
      details: (map['details'] as String?) ?? '',
      captures: ((map['captures'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      order: (map['order'] as num?)?.toInt() ?? 0,
      done: (map['done'] as bool?) ?? false,
      sent: (map['sent'] as bool?) ?? false,
      draft: (map['draft'] as bool?) ?? false,
    );
  }
}

/// Ordena las tareas como se ven en pantalla: cada tarea suelta o general
/// según su `order`, y las subtareas justo debajo de su general.
List<TaskItem> orderedTasks(List<TaskItem> all) {
  final ids = all.map((t) => t.id).toSet();
  int byOrder(TaskItem a, TaskItem b) => a.order.compareTo(b.order);
  // Una subtarea cuyo general ya no existe se trata como suelta.
  bool isTop(TaskItem t) => t.parentId == null || !ids.contains(t.parentId);

  final top = all.where(isTop).toList()..sort(byOrder);
  final result = <TaskItem>[];
  for (final t in top) {
    result.add(t);
    if (t.isGeneral) {
      final children = all.where((c) => c.parentId == t.id).toList()
        ..sort(byOrder);
      result.addAll(children);
    }
  }
  return result;
}
