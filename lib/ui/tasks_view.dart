import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_store.dart';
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
  final Map<String, GlobalKey> _itemKeys = {};
  String? _highlightId;
  Timer? _highlightTimer;
  bool _showDone = false;

  /// Orden "optimista": al soltar una tarea se aplica al instante en
  /// pantalla, sin esperar a que se guarde. Así no parpadea.
  final Map<String, int> _orderOverride = {};

  GlobalKey _keyFor(String id) => _itemKeys.putIfAbsent(id, GlobalKey.new);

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
    });
    Future.delayed(AppDurations.normal, () {
      final ctx = _itemKeys[next.id]?.currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(
          ctx,
          duration: AppDurations.slow,
          curve: Curves.easeOutCubic,
          alignment: 0.3,
        );
      }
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
      error: (e, _) => Center(child: Text('Error: $e')),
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

  Widget _generalCard(TaskItem g, List<TaskItem> all, {int? dragIndex}) {
    final children = all.where((c) => c.parentId == g.id).toList()
      ..sort(_byOrder);
    final pendingKids = children.where((c) => !c.done).toList();
    final doneKids = children.where((c) => c.done).toList();
    final countable = children.where((c) => !c.draft).length;
    final open = _expanded.contains(g.id);
    final highlighted = _highlightId == g.id;

    return _Swipeable(
      task: g,
      onToggleDone: () => _toggleDone(g),
      onDelete: () => _delete(g, all),
      child: AnimatedContainer(
        key: _keyFor(g.id),
        duration: AppDurations.normal,
        decoration: BoxDecoration(
          color: g.draft
              ? Colors.black.withValues(alpha: 0.35)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: highlighted
                ? AppColors.gold
                : (open ? AppColors.blue700 : AppColors.border),
            width: highlighted ? 1.6 : 1,
          ),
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
              child: Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Row(
                  children: [
                    AnimatedRotation(
                      turns: open ? 0.25 : 0,
                      duration: AppDurations.normal,
                      curve: Curves.easeOutBack,
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(Icons.chevron_right, color: AppColors.gold),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        g.draft ? '${g.title} · borrador' : g.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          fontStyle: g.draft ? FontStyle.italic : null,
                          color: g.done || g.draft
                              ? AppColors.textMuted
                              : AppColors.text,
                          decoration:
                              g.done ? TextDecoration.lineThrough : null,
                        ),
                      ),
                    ),
                    if (countable > 0)
                      Text(
                        '${doneKids.where((c) => !c.draft).length}/$countable',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                    IconButton(
                      tooltip: 'Agregar subtarea',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.add, color: AppColors.blue300),
                      onPressed: () => _openEditor(parentId: g.id),
                    ),
                    if (dragIndex != null)
                      _handle(dragIndex)
                    else
                      const SizedBox(width: 12),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: AppDurations.normal,
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: !open
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      child: Column(
                        children: [
                          if (children.isEmpty)
                            TextButton.icon(
                              onPressed: () => _openEditor(parentId: g.id),
                              icon: const Icon(Icons.add),
                              label: const Text('Agregar subtarea'),
                            ),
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
    final highlighted = _highlightId == t.id;
    final draft = t.draft;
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
        decoration: BoxDecoration(
          // Borrador: caja oscura y casi transparente (no está terminada).
          color: draft
              ? Colors.black.withValues(alpha: 0.35)
              : AppColors.surfaceHigh.withValues(alpha: t.done ? 0.5 : 1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: highlighted
                ? AppColors.gold
                : (draft
                    ? AppColors.textMuted.withValues(alpha: 0.35)
                    : AppColors.border),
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
                _CheckCircle(done: t.done, onTap: () => _toggleDone(t)),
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
                  child: Text(
                    draft ? '${t.title} · borrador' : t.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      fontStyle: draft ? FontStyle.italic : null,
                      color: t.done || draft
                          ? AppColors.textMuted
                          : AppColors.text,
                      decoration: t.done ? TextDecoration.lineThrough : null,
                    ),
                  ),
                ),
              ),
              if (t.sent && !t.done)
                const Tooltip(
                  message: 'Ya se usó en un prompt',
                  child: Icon(Icons.send_rounded,
                      size: 14, color: AppColors.goldDeep),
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
class _CheckCircle extends StatelessWidget {
  const _CheckCircle({required this.done, required this.onTap});
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      icon: TweenAnimationBuilder<double>(
        key: ValueKey(done),
        tween: Tween(begin: 0.6, end: 1),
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
              color: done ? AppColors.gold : AppColors.textMuted,
              width: 2,
            ),
          ),
          child: done
              ? const Icon(Icons.check, size: 14, color: AppColors.background)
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
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: value),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => LinearProgressIndicator(
                  value: v,
                  minHeight: 4,
                  backgroundColor: AppColors.border,
                  color: AppColors.gold,
                ),
              ),
            ),
          ),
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
