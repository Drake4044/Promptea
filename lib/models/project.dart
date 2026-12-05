/// Un proyecto agrupa tareas (por ejemplo "Pulso").
class Project {
  const Project({
    required this.id,
    required this.name,
    this.context = '',
    this.order = 0,
  });

  final String id;
  final String name;

  /// Contexto fijo que se suma a cada prompt de este proyecto.
  /// Ejemplo: "App Android con Java y WebView".
  final String context;

  final int order;

  Project copyWith({String? name, String? context, int? order}) {
    return Project(
      id: id,
      name: name ?? this.name,
      context: context ?? this.context,
      order: order ?? this.order,
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'context': context,
        'order': order,
      };

  factory Project.fromMap(String id, Map<String, dynamic> map) {
    return Project(
      id: id,
      name: (map['name'] as String?) ?? '',
      context: (map['context'] as String?) ?? '',
      order: (map['order'] as num?)?.toInt() ?? 0,
    );
  }
}
