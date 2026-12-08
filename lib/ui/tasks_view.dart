import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_store.dart';
import '../data/errors.dart';
import '../models/project.dart';
import '../models/task_item.dart';
import '../prompt/next_task.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';
import 'dialogs.dart';
import 'feedback.dart';
import 'new_task_sheet.dart';
import 'task_editor_screen.dart';
import 'widgets.dart';

/// Lista de tareas de un proyecto, en versión minimalista:
/// cada tarea muestra solo el círculo para tildar, un punto de color
/// (azul = cambio, dorado = error), el título y los puntos para moverla.
class TasksView extends ConsumerStatefulWidget {
  const TasksView({super.key, required this.project});

  final Project project;

  @override
  ConsumerState<TasksView> createState() => TasksViewState();
}

class TasksViewState extends ConsumerState<TasksView> {
  final Set<String> _expanded = {};

  /// Tareas que ya hicieron su animación de entrada. Así no se repite
  /// (por ejemplo, en la copia que se ve al arrastrar una tarea).
  final Set<String> _seen = {};

  /// Solo la tarea a la que "¿Qué sigo?" tiene que bajar lleva esta llave.
  final _scrollKey = GlobalKey();
  String? _scrollTargetId;
  String? _highlightId;
  Timer? _highlightTimer;
  bool _showDone = false;

  /// Orden "optimista": al soltar una tarea se aplica al instante en
  /// pantalla, sin esperar a que se guarde. Así no parpadea.
  final Map<String, int> _orderOverride = {};

  Key? _keyFor(String id) => id == _scrollTargetId ? _scrollKey : null;

  @override
  void dispose() {
    _highlightTimer?.cancel();
    super.dispose();
  }

  AppStore? get _store => ref.read(storeProvider);

  int _order(TaskItem t) => _orderOverride[t.id] ?? t.order;
  int _byOrder(TaskItem a, TaskItem b) => _order(a).compareTo(_order(b));

  /// Tarea nueva: modal por pasos. Tarea existente (o borrador): editor.
  void _openEditor({TaskItem? task, String? parentId}) {
    if (task == null) {
      showNewTaskSheet(context, ref, project: widget.project, parentId: parentId);
      return;
    }
    Navigator.of(context).push(slideRoute(TaskEditorScreen(
      project: widget.project,
      task: task,
    )));
  }

  void _reorder(List<TaskItem> group, int oldIndex, int newIndex,
      List<TaskItem> after) {
    final ids = group.map((t) => t.id).toList();
    ids.insert(newIndex, ids.removeAt(oldIndex));
    final all = [...ids, ...after.map((t) => t.id)];
    setState(() {
      for (var i = 0; i < all.length; i++) {
        _orderOverride[all[i]] = i;
      }
    });
    _store?.reorderTasks(widget.project.id, all);
  }

  Future<void> _toggleDone(TaskItem t) async {
    await _store?.saveTask(t.copyWith(done: !t.done));
  }

  /// Borra con opción de deshacer. Devuelve true si se borró.
  Future<bool> _delete(TaskItem t, List<TaskItem> all) async {
    final store = _store;
    if (store == null) return false;
    final children = all.where((c) => c.parentId == t.id).toList();
    if (t.isGeneral && children.isNotEmpty) {
      final ok = await confirmDialog(
        context,
        title: 'Borrar "${t.title}"',
        message: 'También se borran sus ${children.length} subtareas.',
      );
      if (!ok) return false;
    }
    await store.deleteTask(t);
    if (!mounted) return true;
    await showResultFlash(context, success: false, message: 'Tarea borrada');
    if (!mounted) return true;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('Borraste "${t.title}"'),
        action: SnackBarAction(
          label: 'Deshacer',
          onPressed: () async {
            await store.saveTask(t);
            for (final c in children) {
              await store.saveTask(c);
            }
          },
        ),
      ));
    return true;
  }

  /// "¿Qué sigo?": baja hasta la próxima tarea pendiente y la ilumina.
  void goToNext() {
    final all = ref.read(tasksProvider(widget.project.id)).value ?? const [];
    final next = nextPendingTask(all);
    if (next == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('¡No queda nada pendiente!')),
      );
      return;
    }
    setState(() {
      if (next.parentId != null) _expanded.add(next.parentId!);
      _highlightId = next.id;
      _scrollTargetId = next.id;
    });
    Future.delayed(AppDurations.normal, () async {
      final ctx = _scrollKey.currentContext;
      if (ctx != null && ctx.mounted) {
        await Scrollable.ensureVisible(
          ctx,
          duration: AppDurations.slow,
          curve: Curves.easeOutCubic,
          alignment: 0.3,
        );
      }
      if (mounted) setState(() => _scrollTargetId = null);
    });
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) setState(() => _highlightId = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(tasksProvider(widget.project.id));
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded,
                  size: 48, color: AppColors.gold),
              const SizedBox(height: 12),
              Text(
                'No se pudieron cargar las tareas: ${friendlyError(e)}.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textMuted),
              ),
            ],
          ),
        ),
      ),
      data: (all) {
        // Cuando lo guardado ya coincide con el orden optimista, se suelta.
        _orderOverride.removeWhere((id, order) =>
            all.any((t) => t.id == id && t.order == order) ||
            !all.any((t) => t.id == id));
        return _buildList(all);
      },
    );
  }

  /// Al arrastrar, la tarea "flota" un poco más grande con brillo dorado.
  Widget _proxy(Widget child, int index, Animation<double> animation) {
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (_, child) {
        final t = Curves.easeOut.transform(animation.value);
        return Transform.scale(
          scale: 1 + 0.03 * t,
          child: Material(
            color: Colors.transparent,
            elevation: 10 * t,
            shadowColor: AppColors.gold.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(14),
            child: child,
          ),
        );
      },
    );
  }

  Widget _buildList(List<TaskItem> all) {
    final ids = all.map((t) => t.id).toSet();
    bool isTop(TaskItem t) => t.parentId == null || !ids.contains(t.parentId);

    final top = all.where(isTop).toList()..sort(_byOrder);
    final pending = top.where((t) => !t.done).toList();
    final done = top.where((t) => t.done).toList();
    final punctual = all.where((t) => t.isPunctual && !t.draft).toList();
    final doneCount = punctual.where((t) => t.done).length;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: _Progress(done: doneCount, total: punctual.length),
        ),
        if (all.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _EmptyTasks(onAdd: () => _openEditor()),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          sliver: SliverReorderableList(
            itemCount: pending.length,
            proxyDecorator: _proxy,
            onReorderItem: (oldIndex, newIndex) =>
                _reorder(pending, oldIndex, newIndex, done),
            itemBuilder: (context, i) {
              final t = pending[i];
              return Padding(
                key: ValueKey(t.id),
                padding: const EdgeInsets.only(bottom: 8),
                child: SlideIn(
                  index: i,
                  style: ref.read(listAnimationProvider),
                  animate: _seen.add(t.id),
                  child: t.isGeneral
                      ? _generalCard(t, all, dragIndex: i)
                      : _taskTile(t, all, dragIndex: i),
                ),
              );
            },
          ),
        ),
        if (done.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            sliver: SliverToBoxAdapter(
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() => _showDone = !_showDone),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      AnimatedRotation(
                        turns: _showDone ? 0.25 : 0,
                        duration: AppDurations.normal,
                        child: const Icon(Icons.chevron_right,
                            color: AppColors.textMuted),
                      ),
                      Text(
                        'Completadas (${done.length})',
                        style: const TextStyle(color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverToBoxAdapter(
            child: AnimatedSize(
              duration: AppDurations.normal,
              curve: Curves.easeOut,
              alignment: Alignment.topCenter,
              child: !_showDone
                  ? const SizedBox(width: double.infinity)
                  : Column(
                      children: [
                        for (final t in done)
                          Padding(
                            key: ValueKey('done-${t.id}'),
                            padding: const EdgeInsets.only(bottom: 8),
                            child: t.isGeneral
                                ? _generalCard(t, all)
                                : _taskTile(t, all),
                          ),
                      ],
                    ),
            ),
          ),
        ),
        // Espacio para que la barra y el botón + no tapen la última tarea.
        const SliverToBoxAdapter(child: SizedBox(height: 140)),
      ],
    );
  }

  /// Puntos para arrastrar: mover la tarea es inmediato, sin mantener apretado.
  Widget _handle(int index) => ReorderableDragStartListener(
        index: index,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          child: Icon(Icons.drag_indicator, size: 22, color: AppColors.textMuted),
        ),
      );

  /// Caja de una tarea: misma forma y color para generales y puntuales.
  BoxDecoration _box({
    required bool draft,
    required bool done,
    required bool highlighted,
    bool open = false,
  }) {
    return BoxDecoration(
      // Borrador: caja oscura y casi transparente (no está terminada).
      color: draft
          ? Colors.black.withValues(alpha: 0.35)
          : AppColors.surfaceHigh.withValues(alpha: done ? 0.5 : 1),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(
        color: highlighted
            ? AppColors.gold
            : draft
                ? AppColors.textMuted.withValues(alpha: 0.35)
                : (open ? AppColors.blue700 : AppColors.border),
        width: highlighted ? 1.6 : 1,
      ),
      boxShadow: highlighted
          ? [
              BoxShadow(
                color: AppColors.gold.withValues(alpha: 0.35),
                blurRadius: 18,
              ),
            ]
          : null,
    );
  }

  TextStyle _titleStyle({required bool muted, bool italic = false, Color? color}) =>
      TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        fontStyle: italic ? FontStyle.italic : null,
        color: muted ? AppColors.textMuted : (color ?? AppColors.text),
      );

  Widget _generalCard(TaskItem g, List<TaskItem> all, {int? dragIndex}) {
    final children = all.where((c) => c.parentId == g.id).toList()
      ..sort(_byOrder);
    final pendingKids = children.where((c) => !c.done).toList();
    final doneKids = children.where((c) => c.done).toList();
    final countable = children.where((c) => !c.draft).length;
    final doneCountable = doneKids.where((c) => !c.draft).length;
    final open = _expanded.contains(g.id);

    return _Swipeable(
      task: g,
      onToggleDone: () => _toggleDone(g),
      onDelete: () => _delete(g, all),
      child: AnimatedContainer(
        key: _keyFor(g.id),
        duration: AppDurations.normal,
        decoration: _box(
          draft: g.draft,
          done: g.done,
          highlighted: _highlightId == g.id,
          open: open,
        ),
        child: Column(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => setState(() {
                open ? _expanded.remove(g.id) : _expanded.add(g.id);
              }),
              // Mantener apretado: editar la tarea general.
              onLongPress: () => _openEditor(task: g),
              child: Row(
                children: [
                  AnimatedRotation(
                    turns: open ? 0.25 : 0,
                    duration: AppDurations.normal,
                    curve: Curves.easeOutBack,
                    child: const Padding(
                      padding: EdgeInsets.all(12),
                      child: Icon(Icons.chevron_right,
                          size: 22, color: AppColors.gold),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: StrikeText(
                        g.draft ? '${g.title} · borrador' : g.title,
                        struck: g.done,
                        style: _titleStyle(
                          muted: g.done || g.draft,
                          italic: g.draft,
                        ),
                      ),
                    ),
                  ),
                  if (countable > 0)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: AnimatedSwitcher(
                        duration: AppDurations.normal,
                        transitionBuilder: (child, anim) => ScaleTransition(
                          scale: anim,
                          child: child,
                        ),
                        child: Text(
                          '$doneCountable/$countable',
                          key: ValueKey('$doneCountable/$countable'),
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.gold,
                          ),
                        ),
                      ),
                    ),
                  if (dragIndex != null)
                    _handle(dragIndex)
                  else
                    const SizedBox(width: 14),
                ],
              ),
            ),
            AnimatedSize(
              duration: AppDurations.normal,
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: !open
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
                      child: Column(
                        children: [
                          ReorderableListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            buildDefaultDragHandles: false,
                            proxyDecorator: _proxy,
                            itemCount: pendingKids.length,
                            onReorderItem: (oldIndex, newIndex) => _reorder(
                              pendingKids,
                              oldIndex,
                              newIndex,
                              doneKids,
                            ),
                            itemBuilder: (_, i) {
                              final c = pendingKids[i];
                              return Padding(
                                key: ValueKey(c.id),
                                padding: const EdgeInsets.only(top: 6),
                                child: _taskTile(c, all, dragIndex: i),
                              );
                            },
                          ),
                          for (final c in doneKids)
                            Padding(
                              key: ValueKey('kid-done-${c.id}'),
                              padding: const EdgeInsets.only(top: 6),
                              child: _taskTile(c, all),
                            ),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () => _openEditor(parentId: g.id),
                              icon: const Icon(Icons.add, size: 18),
                              label: const Text('Subtarea'),
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.blue300,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _taskTile(TaskItem t, List<TaskItem> all, {int? dragIndex}) {
    final draft = t.draft;
    // "Prompteada": ya se mandó a Claude, pero todavía no está completada.
    final prompted = t.sent && !t.done && !draft;
    final dotColor = draft
        ? AppColors.textMuted
        : (t.kind == TaskKind.error ? AppColors.gold : AppColors.blue300);

    return _Swipeable(
      task: t,
      onToggleDone: () => _toggleDone(t),
      onDelete: () => _delete(t, all),
      child: AnimatedContainer(
        key: _keyFor(t.id),
        duration: AppDurations.normal,
        decoration: _box(
          draft: draft,
          done: t.done,
          highlighted: _highlightId == t.id,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _openEditor(task: t),
          child: Row(
            children: [
              if (draft)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Icon(Icons.edit_note,
                      color: AppColors.textMuted, size: 22),
                )
              else
                SparkBurst(
                  trigger: t.done,
                  child: _CheckCircle(
                    done: t.done,
                    prompted: prompted,
                    onTap: () => _toggleDone(t),
                  ),
                ),
              Container(
                width: 7,
                height: 7,
                margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: StrikeText(
                    draft ? '${t.title} · borrador' : t.title,
                    struck: t.done,
                    style: _titleStyle(
                      muted: t.done || draft,
                      italic: draft,
                      color: prompted ? AppColors.blue100 : null,
                    ),
                  ),
                ),
              ),
              AnimatedSwitcher(
                duration: AppDurations.normal,
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: SizeTransition(
                    sizeFactor: anim,
                    axis: Axis.horizontal,
                    child: child,
                  ),
                ),
                child: prompted
                    ? const Padding(
                        key: ValueKey('prompted'),
                        padding: EdgeInsets.only(left: 6),
                        child: Text(
                          'prompteada',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.gold,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      )
                    : const SizedBox.shrink(key: ValueKey('none')),
              ),
              if (dragIndex != null)
                _handle(dragIndex)
              else
                const SizedBox(width: 14),
            ],
          ),
        ),
      ),
    );
  }
}

/// Deslizar a la derecha: completar (o volver a pendiente).
/// Deslizar a la izquierda: borrar.
class _Swipeable extends StatelessWidget {
  const _Swipeable({
    required this.task,
    required this.child,
    required this.onToggleDone,
    required this.onDelete,
  });

  final TaskItem task;
  final Widget child;
  final VoidCallback onToggleDone;
  final Future<bool> Function() onDelete;

  @override
  Widget build(BuildContext context) {
    Widget bg(Color color, IconData icon, String text, Alignment align) {
      return Container(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(14),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        alignment: align,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 8),
            Text(text, style: TextStyle(color: color)),
          ],
        ),
      );
    }

    return Dismissible(
      key: ValueKey('swipe-${task.id}-${task.done}'),
      // Un borrador no se completa: primero hay que terminarlo.
      direction: task.draft
          ? DismissDirection.endToStart
          : DismissDirection.horizontal,
      background: bg(
        AppColors.success,
        task.done ? Icons.undo : Icons.check_circle,
        task.done ? 'Pendiente' : 'Completar',
        Alignment.centerLeft,
      ),
      secondaryBackground: bg(
        AppColors.danger,
        Icons.delete_outline,
        'Borrar',
        Alignment.centerRight,
      ),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          onToggleDone();
          return false; // la tarea vuelve a su lugar con el nuevo estado
        }
        return onDelete();
      },
      child: child,
    );
  }
}

/// Círculo para tildar, con rebote al completar.
/// Pendiente: aro gris. Prompteada: aro dorado con un punto adentro
/// (casi completada). Completada: círculo dorado con tilde.
class _CheckCircle extends StatefulWidget {
  const _CheckCircle({
    required this.done,
    required this.onTap,
    this.prompted = false,
  });
  final bool done;
  final bool prompted;
  final VoidCallback onTap;

  @override
  State<_CheckCircle> createState() => _CheckCircleState();
}

class _CheckCircleState extends State<_CheckCircle> {
  /// El rebote se hace solo cuando el estado CAMBIA (al tildar), no cuando
  /// el círculo se vuelve a dibujar: por ejemplo, al soltar una tarea que
  /// moviste. Eso era el pequeño parpadeo al reordenar.
  bool _changed = false;

  @override
  void didUpdateWidget(_CheckCircle old) {
    super.didUpdateWidget(old);
    if (old.done != widget.done || old.prompted != widget.prompted) {
      _changed = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final done = widget.done;
    final prompted = widget.prompted;
    return IconButton(
      onPressed: widget.onTap,
      icon: TweenAnimationBuilder<double>(
        key: ValueKey('$done-$prompted'),
        tween: Tween(begin: _changed ? 0.6 : 1.0, end: 1.0),
        duration: AppDurations.slow,
        curve: Curves.elasticOut,
        builder: (_, scale, child) =>
            Transform.scale(scale: scale, child: child),
        child: AnimatedContainer(
          duration: AppDurations.normal,
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? AppColors.gold : Colors.transparent,
            border: Border.all(
              color: done || prompted ? AppColors.gold : AppColors.textMuted,
              width: 2,
            ),
          ),
          alignment: Alignment.center,
          child: done
              ? const Icon(Icons.check, size: 14, color: AppColors.background)
              : prompted
                  ? Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.gold,
                      ),
                    )
                  : null,
        ),
      ),
    );
  }
}

/// Avance del proyecto: una barra fina y el conteo. Nada más.
class _Progress extends StatelessWidget {
  const _Progress({required this.done, required this.total});
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final value = total == 0 ? 0.0 : done / total;
    return Padding(
      // Más aire entre la barra de arriba y las tareas.
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      child: Row(
        children: [
          Expanded(child: GlowProgress(value: value)),
          const SizedBox(width: 12),
          Text(
            '$done/$total',
            style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

class _EmptyTasks extends StatelessWidget {
  const _EmptyTasks({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SlideIn(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.checklist_rtl, size: 56, color: AppColors.blue700),
            const SizedBox(height: 12),
            const Text(
              'Sin tareas todavía.',
              style: TextStyle(color: AppColors.textMuted),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: const Text('Crear la primera'),
            ),
          ],
        ),
      ),
    );
  }
}
