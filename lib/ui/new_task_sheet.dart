import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_store.dart';
import '../models/project.dart';
import '../models/task_item.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';
import 'feedback.dart';
import 'widgets.dart';

/// Abre el modal para crear una tarea en 4 pasos:
/// 1. Tipo  2. Título  3. Qué cambiar / datos del error  4. Opcionales.
///
/// Si lo cerrás sin terminar y escribiste algo, se guarda como borrador.
Future<void> showNewTaskSheet(
  BuildContext context,
  WidgetRef ref, {
  required Project project,
  String? parentId,
}) async {
  final form = _TaskForm(parentId: parentId);
  // Modal fijo en la parte de arriba de la pantalla: al abrirse el
  // teclado no se mueve ni queda tapado; solo se achica si hace falta.
  final created = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cerrar',
    barrierColor: Colors.black.withValues(alpha: 0.6),
    transitionDuration: AppDurations.normal,
    pageBuilder: (_, _, _) => _NewTaskSheet(project: project, form: form),
    transitionBuilder: (_, animation, _, child) {
      final curved =
          CurvedAnimation(parent: animation, curve: Curves.easeOutBack);
      return FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, -0.06), end: Offset.zero)
              .animate(curved),
          child: ScaleTransition(
            scale: Tween(begin: 0.92, end: 1.0).animate(curved),
            alignment: Alignment.topCenter,
            child: child,
          ),
        ),
      );
    },
  );

  final store = ref.read(storeProvider);
  if (store == null) return;

  final finished = created == true;
  // Los campos de texto no se liberan con dispose() a propósito:
  // el modal todavía los usa mientras termina su animación de cierre.
  if (!finished && !form.hasContent) return; // no escribió nada

  final all = ref.read(tasksProvider(project.id)).value ?? const <TaskItem>[];
  final task = form.toTask(
    projectId: project.id,
    order: _nextOrder(all, form.kind == TaskKind.general ? null : form.parentId),
    draft: !finished,
  );
  await store.saveTask(task);

  if (!context.mounted) return;
  if (finished) {
    await showResultFlash(context, success: true, message: '¡Tarea creada!');
  } else {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(
        content: Text('Quedó guardada como borrador. Tocala para terminarla.'),
      ));
  }
}

int _nextOrder(List<TaskItem> all, String? parentId) {
  final siblings = all.where((t) => t.parentId == parentId);
  if (siblings.isEmpty) return 0;
  return siblings.map((t) => t.order).reduce((a, b) => a > b ? a : b) + 1;
}

/// Los datos que se van cargando en el modal. Vive afuera del modal
/// para poder guardar el borrador cuando se cierra.
class _TaskForm {
  _TaskForm({this.parentId});

  TaskKind kind = TaskKind.change;
  String? parentId;
  final title = TextEditingController();
  final description = TextEditingController();
  final steps = TextEditingController();
  final happens = TextEditingController();
  final should = TextEditingController();
  final details = TextEditingController();
  final capture = TextEditingController();
  final captures = <String>[];

  List<TextEditingController> get _fields =>
      [title, description, steps, happens, should, details, capture];

  bool get hasContent =>
      captures.isNotEmpty || _fields.any((c) => c.text.trim().isNotEmpty);

  TaskItem toTask({
    required String projectId,
    required int order,
    required bool draft,
  }) {
    final pendingCapture = capture.text.trim();
    final t = title.text.trim();
    return TaskItem(
      id: newId(),
      projectId: projectId,
      parentId: kind == TaskKind.general ? null : parentId,
      kind: kind,
      title: t.isEmpty ? 'Borrador sin título' : t,
      description: description.text.trim(),
      steps: steps.text.trim(),
      happens: happens.text.trim(),
      should: should.text.trim(),
      details: details.text.trim(),
      captures: [...captures, if (pendingCapture.isNotEmpty) pendingCapture],
      order: order,
      draft: draft,
    );
  }
}

class _NewTaskSheet extends ConsumerStatefulWidget {
  const _NewTaskSheet({required this.project, required this.form});
  final Project project;
  final _TaskForm form;

  @override
  ConsumerState<_NewTaskSheet> createState() => _NewTaskSheetState();
}

class _NewTaskSheetState extends ConsumerState<_NewTaskSheet> {
  int _step = 0;
  bool _forward = true;
  String? _titleError;

  final _titleFocus = FocusNode();
  final _descriptionFocus = FocusNode();
  final _stepsFocus = FocusNode();
  final _happensFocus = FocusNode();
  final _shouldFocus = FocusNode();
  final _detailsFocus = FocusNode();
  final _captureFocus = FocusNode();

  _TaskForm get f => widget.form;
  bool get _isGeneral => f.kind == TaskKind.general;
  int get _totalSteps => _isGeneral ? 2 : 4;
  bool get _isLast => _step == _totalSteps - 1;

  @override
  void dispose() {
    for (final n in [
      _titleFocus,
      _descriptionFocus,
      _stepsFocus,
      _happensFocus,
      _shouldFocus,
      _detailsFocus,
      _captureFocus,
    ]) {
      n.dispose();
    }
    super.dispose();
  }

  void _goTo(int step) {
    setState(() {
      _forward = step > _step;
      _step = step;
    });
    // Enfoca el primer campo del paso nuevo cuando termina de entrar.
    Future.delayed(AppDurations.normal, () {
      if (!mounted) return;
      final node = switch (_step) {
        1 => _titleFocus,
        2 => f.kind == TaskKind.error ? _stepsFocus : _descriptionFocus,
        3 => _detailsFocus,
        _ => null,
      };
      node?.requestFocus();
    });
  }

  bool _checkTitle() {
    if (f.title.text.trim().isEmpty) {
      setState(() => _titleError = 'Escribí un título corto.');
      if (_step != 1) _goTo(1);
      return false;
    }
    return true;
  }

  void _next() {
    if (_step == 1 && !_checkTitle()) return;
    if (_isLast) {
      _create();
    } else {
      _goTo(_step + 1);
    }
  }

  void _create() {
    if (!_checkTitle()) return;
    Navigator.of(context).pop(true);
  }

  void _pickKind(TaskKind kind) {
    setState(() => f.kind = kind);
    _goTo(1);
  }

  void _insertArrow() {
    final c = f.steps;
    final sel = c.selection;
    const arrow = ' → ';
    final start = sel.isValid ? sel.start : c.text.length;
    final end = sel.isValid ? sel.end : c.text.length;
    c.value = TextEditingValue(
      text: c.text.replaceRange(start, end, arrow),
      selection: TextSelection.collapsed(offset: start + arrow.length),
    );
    _stepsFocus.requestFocus();
  }

  void _addCapture() {
    final text = f.capture.text.trim();
    if (text.isEmpty) {
      _create();
      return;
    }
    setState(() {
      f.captures.add(text);
      f.capture.clear();
    });
    _captureFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final top = media.padding.top + 24;
    // Alto disponible arriba del teclado. El modal queda anclado arriba y
    // solo se achica (sin saltos) cuando aparece el teclado.
    final maxHeight =
        media.size.height - media.viewInsets.bottom - top - 16;
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: EdgeInsets.fromLTRB(14, top, 14, 0),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 480, maxHeight: maxHeight),
          child: Material(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(26),
            clipBehavior: Clip.antiAlias,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: AppColors.goldDeep, width: 0.8),
              ),
              child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _header(),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: AnimatedSwitcher(
                    duration: AppDurations.normal,
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.topCenter,
                      children: [...previous, ?current],
                    ),
                    transitionBuilder: (child, anim) {
                      final incoming = child.key == ValueKey(_step);
                      final dx = (incoming == _forward) ? 0.35 : -0.35;
                      return FadeTransition(
                        opacity: anim,
                        child: SlideTransition(
                          position: Tween(
                            begin: Offset(dx, 0),
                            end: Offset.zero,
                          ).animate(anim),
                          child: child,
                        ),
                      );
                    },
                    child: KeyedSubtree(
                      key: ValueKey(_step),
                      child: _stepBody(),
                    ),
                  ),
                ),
              ),
              _footer(),
            ],
          ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 8, 4),
      child: Column(
        children: [
          Row(
            children: [
              const Text(
                'Nueva tarea',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(width: 12),
              for (var i = 0; i < _totalSteps; i++)
                AnimatedContainer(
                  duration: AppDurations.normal,
                  margin: const EdgeInsets.only(right: 5),
                  width: i == _step ? 22 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: i <= _step ? AppColors.gold : AppColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              const Spacer(),
              IconButton(
                tooltip: 'Cerrar',
                icon: const Icon(Icons.close, color: AppColors.textMuted),
                onPressed: () => Navigator.of(context).pop(false),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _question(String text, [String? help]) => Padding(
        padding: const EdgeInsets.only(bottom: 14, top: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Desde el paso 3, recordatorio del título que pusiste,
            // para escribir lo que sigue en base a eso.
            if (_step >= 2 && f.title.text.trim().isNotEmpty)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.blue900.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: (f.kind == TaskKind.error
                            ? AppColors.gold
                            : AppColors.blue300)
                        .withValues(alpha: 0.6),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      f.kind == TaskKind.error
                          ? Icons.bug_report_outlined
                          : Icons.auto_fix_high,
                      size: 18,
                      color: f.kind == TaskKind.error
                          ? AppColors.gold
                          : AppColors.blue300,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        f.title.text.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            Text(
              text,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            if (help != null) ...[
              const SizedBox(height: 4),
              Text(help, style: const TextStyle(color: AppColors.textMuted)),
            ],
          ],
        ),
      );

  Widget _stepBody() {
    switch (_step) {
      case 0:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _question('¿Qué tipo de tarea es?'),
            _KindOption(
              icon: Icons.auto_fix_high,
              color: AppColors.blue300,
              title: 'Cambio',
              subtitle: 'Algo para cambiar o agregar',
              selected: f.kind == TaskKind.change,
              onTap: () => _pickKind(TaskKind.change),
            ),
            _KindOption(
              icon: Icons.bug_report_outlined,
              color: AppColors.gold,
              title: 'Error',
              subtitle: 'Algo que funciona mal',
              selected: f.kind == TaskKind.error,
              onTap: () => _pickKind(TaskKind.error),
            ),
            if (f.parentId == null)
              _KindOption(
                icon: Icons.folder_open,
                color: AppColors.textMuted,
                title: 'General',
                subtitle: 'Agrupa varias subtareas',
                selected: f.kind == TaskKind.general,
                onTap: () => _pickKind(TaskKind.general),
              ),
          ],
        );

      case 1:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _question('Ponele un título'),
            TextField(
              controller: f.title,
              focusNode: _titleFocus,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              textInputAction:
                  _isLast ? TextInputAction.done : TextInputAction.next,
              onChanged: (_) {
                if (_titleError != null) setState(() => _titleError = null);
              },
              onSubmitted: (_) => _next(),
              decoration: InputDecoration(
                errorText: _titleError,
                hintText: switch (f.kind) {
                  TaskKind.general => 'Ej: Pantalla de rutinas',
                  TaskKind.change => 'Ej: Botón Empezar fijo abajo',
                  TaskKind.error => 'Ej: Se pierde el progreso',
                },
              ),
            ),
          ],
        );

      case 2:
        if (f.kind == TaskKind.error) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _question('¿Qué pasa?', 'Todo es opcional, pero ayuda mucho.'),
              TextField(
                controller: f.steps,
                focusNode: _stepsFocus,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => _happensFocus.requestFocus(),
                decoration: InputDecoration(
                  labelText: 'Pasos',
                  hintText: 'abro rutina → toco ejercicio',
                  suffixIcon: IconButton(
                    tooltip: 'Agregar →',
                    onPressed: _insertArrow,
                    icon: const Text(
                      '→',
                      style: TextStyle(fontSize: 20, color: AppColors.gold),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: f.happens,
                focusNode: _happensFocus,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => _shouldFocus.requestFocus(),
                decoration: const InputDecoration(
                  labelText: 'Pasa',
                  hintText: 'se pierde el progreso (segundo 0:04)',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: f.should,
                focusNode: _shouldFocus,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => _next(),
                decoration: const InputDecoration(
                  labelText: 'Debería',
                  hintText: 'mantener el progreso',
                ),
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _question('¿Qué querés cambiar?', 'Una idea, en una o dos oraciones.'),
            TextField(
              controller: f.description,
              focusNode: _descriptionFocus,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _next(),
              decoration: const InputDecoration(
                hintText: 'Que el botón "Empezar" quede fijo abajo.',
              ),
            ),
          ],
        );

      default:
        final generals = (ref.watch(tasksProvider(widget.project.id)).value ??
                const <TaskItem>[])
            .where((t) => t.isGeneral && !t.draft)
            .toList()
          ..sort((a, b) => a.order.compareTo(b.order));
        final parentValue =
            generals.any((g) => g.id == f.parentId) ? f.parentId : null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _question('¿Algo más?', 'Opcional. Si no, tocá Crear tarea.'),
            if (generals.isNotEmpty) ...[
              DropdownButtonFormField<String?>(
                initialValue: parentValue,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Pertenece a'),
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
                onChanged: (v) => setState(() => f.parentId = v),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: f.details,
              focusNode: _detailsFocus,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _captureFocus.requestFocus(),
              decoration: const InputDecoration(
                labelText: 'Detalles',
                hintText: 'colores, tiempos, textos… o vacío = "decidí vos"',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: f.capture,
              focusNode: _captureFocus,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _addCapture(),
              decoration: InputDecoration(
                labelText: 'Captura',
                hintText: 'qué muestra la imagen o el video',
                suffixIcon: IconButton(
                  tooltip: 'Agregar captura',
                  icon: const Icon(Icons.add_photo_alternate_outlined,
                      color: AppColors.gold),
                  onPressed: _addCapture,
                ),
              ),
            ),
            if (f.captures.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in f.captures)
                    InputChip(
                      label: Text(c),
                      onDeleted: () => setState(() => f.captures.remove(c)),
                      side: const BorderSide(color: AppColors.goldDeep),
                    ),
                ],
              ),
            ],
          ],
        );
    }
  }

  /// Botones al pie del modal, justo arriba del teclado:
  /// en los pasos intermedios solo "Siguiente"; en el último, "Crear tarea".
  Widget _footer() {
    if (_step == 0) return const SizedBox(height: 12);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Atrás',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => _goTo(_step - 1),
          ),
          const Spacer(),
          AnimatedSwitcher(
            duration: AppDurations.normal,
            transitionBuilder: (child, anim) => ScaleTransition(
              scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
              child: FadeTransition(opacity: anim, child: child),
            ),
            child: _isLast
                ? Pressable(
                    key: const ValueKey('create'),
                    child: SizedBox(
                      height: 56,
                      child: FilledButton.icon(
                        onPressed: _create,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.gold,
                          foregroundColor: AppColors.background,
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                        ),
                        icon: const Icon(Icons.check_rounded, size: 26),
                        label: const Text(
                          'Crear tarea',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  )
                : Pressable(
                    key: const ValueKey('next'),
                    child: SizedBox(
                      height: 52,
                      child: FilledButton.icon(
                        onPressed: _next,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.blue500,
                          padding: const EdgeInsets.symmetric(horizontal: 22),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
                        icon: const Icon(Icons.arrow_forward),
                        label: const Text('Siguiente'),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _KindOption extends StatelessWidget {
  const _KindOption({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: selected
            ? color.withValues(alpha: 0.14)
            : AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: selected ? color : AppColors.border,
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color.withValues(alpha: 0.15),
                  ),
                  child: Icon(icon, color: color),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: const TextStyle(color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
