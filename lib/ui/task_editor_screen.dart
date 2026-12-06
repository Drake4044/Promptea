import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_store.dart';
import '../models/project.dart';
import '../models/task_item.dart';
import '../prompt/prompt_builder.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';
import 'dialogs.dart';
import 'feedback.dart';
import 'widgets.dart';

/// Crear o editar una tarea. Los campos cambian según el tipo, cada uno
/// trae un ejemplo, y abajo se ve en vivo cómo queda en el prompt.
class TaskEditorScreen extends ConsumerStatefulWidget {
  const TaskEditorScreen({
    super.key,
    required this.project,
    this.task,
    this.initialParentId,
    this.initialKind,
  });

  final Project project;
  final TaskItem? task;
  final String? initialParentId;
  final TaskKind? initialKind;

  @override
  ConsumerState<TaskEditorScreen> createState() => _TaskEditorScreenState();
}

class _TaskEditorScreenState extends ConsumerState<TaskEditorScreen> {
  late TaskKind _kind;
  String? _parentId;
  late final _title = TextEditingController(text: widget.task?.title ?? '');
  late final _description =
      TextEditingController(text: widget.task?.description ?? '');
  late final _steps = TextEditingController(text: widget.task?.steps ?? '');
  late final _happens = TextEditingController(text: widget.task?.happens ?? '');
  late final _should = TextEditingController(text: widget.task?.should ?? '');
  late final _details = TextEditingController(text: widget.task?.details ?? '');
  final _newCapture = TextEditingController();
  late List<String> _captures = [...?widget.task?.captures];
  String? _titleError;
  bool _leaving = false;

  bool get _editing => widget.task != null;

  /// Hay cambios sin guardar respecto de la tarea original.
  bool get _isDirty {
    final o = widget.task;
    if (o == null) {
      return [_title, _description, _steps, _happens, _should, _details]
              .any((c) => c.text.trim().isNotEmpty) ||
          _captures.isNotEmpty;
    }
    return o.kind != _kind ||
        o.parentId != (_kind == TaskKind.general ? null : _parentId) ||
        o.title != _title.text.trim() ||
        o.description != _description.text.trim() ||
        o.steps != _steps.text.trim() ||
        o.happens != _happens.text.trim() ||
        o.should != _should.text.trim() ||
        o.details != _details.text.trim() ||
        o.captures.join('\n') != _captures.join('\n');
  }

  /// Al salir con cambios: guardar, descartar o seguir editando.
  Future<void> _confirmLeave(List<TaskItem> all) async {
    final choice = await showAnimatedDialog<String>(
      context,
      AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: AppColors.goldDeep, width: 0.6),
        ),
        title: const Text('¿Guardar los cambios?'),
        content: const Text('Modificaste esta tarea y no la guardaste.'),
        actions: [
          Builder(
            builder: (ctx) => TextButton(
              onPressed: () => Navigator.of(ctx).pop('stay'),
              child: const Text('Seguir editando'),
            ),
          ),
          Builder(
            builder: (ctx) => TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              onPressed: () => Navigator.of(ctx).pop('discard'),
              child: const Text('Descartar'),
            ),
          ),
          Builder(
            builder: (ctx) => FilledButton(
              onPressed: () => Navigator.of(ctx).pop('save'),
              child: const Text('Guardar'),
            ),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'save') {
      await _save(all);
    } else if (choice == 'discard') {
      setState(() => _leaving = true);
      Navigator.of(context).pop();
    }
  }

  @override
  void initState() {
    super.initState();
    _kind = widget.task?.kind ?? widget.initialKind ?? TaskKind.change;
    _parentId = widget.task?.parentId ?? widget.initialParentId;
    for (final c in [_title, _description, _steps, _happens, _should, _details]) {
      c.addListener(_refresh);
    }
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    for (final c in [
      _title,
      _description,
      _steps,
      _happens,
      _should,
      _details,
      _newCapture,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  TaskItem _draft(int order) {
    final base = widget.task ??
        TaskItem(
          id: newId(),
          projectId: widget.project.id,
          kind: _kind,
          title: '',
          order: order,
        );
    final isGeneral = _kind == TaskKind.general;
    return base.copyWith(
      kind: _kind,
      title: _title.text.trim(),
      description: _description.text.trim(),
      steps: _steps.text.trim(),
      happens: _happens.text.trim(),
      should: _should.text.trim(),
      details: _details.text.trim(),
      captures: _captures,
      parentId: isGeneral ? null : _parentId,
      clearParent: isGeneral || _parentId == null,
    );
  }

  Future<void> _save(List<TaskItem> all) async {
    if (_title.text.trim().isEmpty) {
      setState(() => _titleError = 'Poné un título corto.');
      return;
    }
    final store = ref.read(storeProvider);
    if (store == null) return;

    // Una tarea nueva (o que cambió de general) va al final de su grupo.
    final parentChanged = _editing && widget.task!.parentId != _parentId;
    var order = widget.task?.order ?? 0;
    if (!_editing || parentChanged) {
      final group = _kind == TaskKind.general ? null : _parentId;
      final siblings = all.where(
        (t) => t.parentId == group && t.id != widget.task?.id,
      );
      order = siblings.isEmpty
          ? 0
          : siblings.map((t) => t.order).reduce((a, b) => a > b ? a : b) + 1;
    }

    // Al guardar, un borrador pasa a ser una tarea terminada.
    final wasDraft = widget.task?.draft ?? false;
    final task = _draft(order).copyWith(order: order, draft: false);
    await store.saveTask(task);
    if (!mounted) return;
    setState(() => _leaving = true);
    final navigator = Navigator.of(context);
    navigator.pop();
    showResultFlash(
      navigator.context,
      success: true,
      message: !_editing || wasDraft ? '¡Tarea creada!' : 'Cambios guardados',
    );
  }

  Future<void> _delete(List<TaskItem> all) async {
    final store = ref.read(storeProvider);
    final task = widget.task;
    if (store == null || task == null) return;
    final kids = all.where((t) => t.parentId == task.id).length;
    final ok = await confirmDialog(
      context,
      title: 'Borrar "${task.title}"',
      message: kids == 0
          ? 'No se puede deshacer.'
          : 'También se borran sus $kids subtareas.',
    );
    if (!ok) return;
    await store.deleteTask(task);
    if (!mounted) return;
    setState(() => _leaving = true);
    final navigator = Navigator.of(context);
    navigator.pop();
    showResultFlash(navigator.context, success: false, message: 'Tarea borrada');
  }

  void _insertArrow() {
    final sel = _steps.selection;
    final text = _steps.text;
    const arrow = ' → ';
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final newText = text.replaceRange(start, end, arrow);
    _steps.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: start + arrow.length),
    );
  }

  void _addCapture() {
    final c = _newCapture.text.trim();
    if (c.isEmpty) return;
    setState(() {
      _captures = [..._captures, c];
      _newCapture.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(tasksProvider(widget.project.id)).value ?? const [];
    final generals = all
        .where((t) => t.isGeneral && t.id != widget.task?.id)
        .toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    final hasChildren =
        _editing && all.any((t) => t.parentId == widget.task!.id);
    final isGeneral = _kind == TaskKind.general;
    final isError = _kind == TaskKind.error;
    // Si la general elegida ya no existe, la tarea queda suelta.
    final parentValue =
        generals.any((g) => g.id == _parentId) ? _parentId : null;

    var i = 0;
    Widget field(Widget child) => SlideIn(
          index: i++,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: child,
          ),
        );

    final isDraft = widget.task?.draft ?? false;
    return PopScope(
      canPop: _leaving || !_isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave(all);
      },
      child: Scaffold(
      // Botón Guardar flotante: sube con el teclado, siempre a mano.
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _save(all),
        backgroundColor: AppColors.gold,
        foregroundColor: AppColors.background,
        icon: const Icon(Icons.check_rounded),
        label: Text(
          isDraft ? 'Terminar' : (_editing ? 'Guardar' : 'Crear'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      appBar: AppBar(
        title: Text(
          isDraft
              ? 'Terminar borrador'
              : (_editing ? 'Editar tarea' : 'Nueva tarea'),
        ),
        actions: [
          if (_editing)
            IconButton(
              tooltip: 'Borrar',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(all),
            ),
          IconButton(
            tooltip: 'Guardar',
            icon: const Icon(Icons.check, color: AppColors.gold),
            onPressed: () => _save(all),
          ),
        ],
      ),
      body: AnimatedBackdrop(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          children: [
            field(
              SegmentedButton<TaskKind>(
                segments: const [
                  ButtonSegment(
                    value: TaskKind.change,
                    label: Text('Cambio'),
                    icon: Icon(Icons.auto_fix_high),
                  ),
                  ButtonSegment(
                    value: TaskKind.error,
                    label: Text('Error'),
                    icon: Icon(Icons.bug_report_outlined),
                  ),
                  ButtonSegment(
                    value: TaskKind.general,
                    label: Text('General'),
                    icon: Icon(Icons.folder_open),
                  ),
                ],
                selected: {_kind},
                onSelectionChanged: (s) {
                  final k = s.first;
                  // Una general con subtareas no puede dejar de ser general.
                  if (hasChildren && k != TaskKind.general) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text(
                        'Esta tarea tiene subtareas: primero movelas o borralas.',
                      ),
                    ));
                    return;
                  }
                  setState(() => _kind = k);
                },
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: AppColors.blue700,
                  selectedForegroundColor: Colors.white,
                ),
              ),
            ),
            field(_KindHelp(kind: _kind)),
            field(TextField(
              controller: _title,
              autofocus: !_editing,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Título',
                errorText: _titleError,
                hintText: switch (_kind) {
                  TaskKind.general => 'Ej: Pantalla de rutinas',
                  TaskKind.change => 'Ej: Botón Empezar fijo abajo',
                  TaskKind.error => 'Ej: Se pierde el progreso al volver',
                },
              ),
            )),
            if (!isGeneral && generals.isNotEmpty)
              field(DropdownButtonFormField<String?>(
                initialValue: parentValue,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Pertenece a (tarea general)',
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Ninguna (tarea suelta)'),
                  ),
                  for (final g in generals)
                    DropdownMenuItem<String?>(
                      value: g.id,
                      child: Text(g.title, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _parentId = v),
              )),
            if (_kind == TaskKind.change)
              field(TextField(
                controller: _description,
                minLines: 2,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Qué cambiar',
                  helperText: 'Una idea, en una o dos oraciones.',
                  hintText: 'Ej: Que el botón "Empezar" quede fijo abajo '
                      'al hacer scroll.',
                ),
              )),
            if (isError) ...[
              field(TextField(
                controller: _steps,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: 'Pasos',
                  helperText: 'Lo que hacés, separado con →',
                  hintText: 'Ej: abro rutina → toco ejercicio → vuelvo atrás',
                  suffixIcon: IconButton(
                    tooltip: 'Agregar →',
                    icon: const Text(
                      '→',
                      style: TextStyle(fontSize: 20, color: AppColors.gold),
                    ),
                    onPressed: _insertArrow,
                  ),
                ),
              )),
              field(TextField(
                controller: _happens,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Pasa',
                  helperText: 'Lo que ves (y en qué segundo del video).',
                  hintText: 'Ej: se pierde el progreso (segundo 0:04)',
                ),
              )),
              field(TextField(
                controller: _should,
                minLines: 1,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Debería (opcional)',
                  helperText: 'Solo si no está ya en "Cambios".',
                  hintText: 'Ej: mantener el progreso',
                ),
              )),
            ],
            if (!isGeneral) ...[
              field(TextField(
                controller: _details,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Detalles (opcional)',
                  helperText: 'Lo que ya decidiste: colores, tiempos, textos. '
                      'Vacío = "decidí vos".',
                  helperMaxLines: 2,
                  hintText: 'Ej: botón dorado, animación de 300 ms',
                ),
              )),
              field(_CapturesField(
                captures: _captures,
                controller: _newCapture,
                onAdd: _addCapture,
                onRemove: (c) => setState(
                  () => _captures = [..._captures]..remove(c),
                ),
              )),
              field(_Preview(
                text: buildPrompt(
                  mode: PromptMode.juntos,
                  projectContext: widget.project.context,
                  generals: [
                    for (final g in generals)
                      if (g.id == parentValue) g,
                  ],
                  tasks: [_draft(0)],
                ),
              )),
            ],
            // Espacio para que el botón flotante no tape el último campo.
            const SizedBox(height: 72),
          ],
        ),
      ),
    ),
    );
  }
}

class _KindHelp extends StatelessWidget {
  const _KindHelp({required this.kind});
  final TaskKind kind;

  @override
  Widget build(BuildContext context) {
    final text = switch (kind) {
      TaskKind.general =>
        'Una tarea grande que agrupa subtareas. Su título va al "Contexto" '
            'del prompt (en qué pantalla o función estamos).',
      TaskKind.change =>
        'Algo puntual para cambiar o agregar. Va en "Cambios".',
      TaskKind.error =>
        'Algo que funciona mal. Va en "Errores" con pasos, qué pasa '
            'y qué debería pasar.',
    };
    return AnimatedSwitcher(
      duration: AppDurations.normal,
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SizeTransition(sizeFactor: anim, child: child),
      ),
      child: Container(
        key: ValueKey(kind),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.blue900.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.blue700.withValues(alpha: 0.6)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.lightbulb_outline, size: 18, color: AppColors.gold),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(fontSize: 13, height: 1.35),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CapturesField extends StatelessWidget {
  const _CapturesField({
    required this.captures,
    required this.controller,
    required this.onAdd,
    required this.onRemove,
  });

  final List<String> captures;
  final TextEditingController controller;
  final VoidCallback onAdd;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: controller,
          textCapitalization: TextCapitalization.sentences,
          onSubmitted: (_) => onAdd(),
          decoration: InputDecoration(
            labelText: 'Capturas (opcional)',
            helperText: 'Qué muestra cada imagen o video. '
                'Los archivos los adjuntás vos en el chat.',
            helperMaxLines: 2,
            hintText: 'Ej: video del error, segundo 0:04',
            suffixIcon: IconButton(
              icon: const Icon(Icons.add_photo_alternate_outlined,
                  color: AppColors.gold),
              onPressed: onAdd,
            ),
          ),
        ),
        if (captures.isNotEmpty) const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in captures)
              InputChip(
                label: Text(c),
                onDeleted: () => onRemove(c),
                backgroundColor: AppColors.surfaceHigh,
                side: const BorderSide(color: AppColors.goldDeep),
              ),
          ],
        ),
      ],
    );
  }
}

/// Vista previa en vivo de cómo queda la tarea en el prompt.
class _Preview extends StatelessWidget {
  const _Preview({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.goldDeep.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLabel('Así queda en el prompt'),
          const SizedBox(height: 10),
          AnimatedSize(
            duration: AppDurations.fast,
            alignment: Alignment.topLeft,
            child: SelectableText(
              text,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                height: 1.45,
                color: AppColors.blue100,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
