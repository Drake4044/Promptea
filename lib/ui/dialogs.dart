import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/project.dart';
import '../theme/app_theme.dart';

/// Abre un diálogo con animación de escala + desvanecido.
Future<T?> showAnimatedDialog<T>(BuildContext context, Widget dialog) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cerrar',
    barrierColor: Colors.black.withValues(alpha: 0.6),
    transitionDuration: AppDurations.normal,
    pageBuilder: (_, _, _) => dialog,
    transitionBuilder: (_, animation, _, child) {
      final curved =
          CurvedAnimation(parent: animation, curve: Curves.easeOutBack);
      return FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: 0.85, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Crear o editar un proyecto. Devuelve el proyecto guardado o null.
Future<Project?> showProjectDialog(
  BuildContext context, {
  Project? project,
  int nextOrder = 0,
}) {
  return showAnimatedDialog<Project>(
    context,
    _ProjectDialog(project: project, nextOrder: nextOrder),
  );
}

class _ProjectDialog extends StatefulWidget {
  const _ProjectDialog({this.project, required this.nextOrder});
  final Project? project;
  final int nextOrder;

  @override
  State<_ProjectDialog> createState() => _ProjectDialogState();
}

class _ProjectDialogState extends State<_ProjectDialog> {
  late final _name = TextEditingController(text: widget.project?.name ?? '');
  late final _context =
      TextEditingController(text: widget.project?.context ?? '');
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _context.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Poné un nombre al proyecto.');
      return;
    }
    final p = widget.project;
    Navigator.of(context).pop(
      p == null
          ? Project(
              id: newId(),
              name: name,
              context: _context.text.trim(),
              order: widget.nextOrder,
            )
          : p.copyWith(name: name, context: _context.text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.project != null;
    return AlertDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: AppColors.goldDeep, width: 0.6),
      ),
      title: Text(editing ? 'Editar proyecto' : 'Nuevo proyecto'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              autofocus: !editing,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Nombre',
                hintText: 'Ej: Pulso',
                errorText: _error,
              ),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _context,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Contexto fijo (opcional)',
                hintText: 'Ej: App Android hecha con Java y WebView, '
                    'con Firebase para el login.',
                helperText: 'Se suma solo al "Contexto" de cada prompt.',
                helperMaxLines: 2,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _save, child: const Text('Guardar')),
      ],
    );
  }
}

/// Pregunta antes de una acción que no se puede deshacer.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Borrar',
}) async {
  final ok = await showAnimatedDialog<bool>(
    context,
    AlertDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Text(title),
      content: Text(message),
      actions: [
        Builder(
          builder: (ctx) => TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
        ),
        Builder(
          builder: (ctx) => FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(confirmLabel),
          ),
        ),
      ],
    ),
  );
  return ok ?? false;
}
