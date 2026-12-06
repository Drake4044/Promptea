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

/// Lista de tareas de un proyecto: generales desplegables con sus
/// subtareas, tareas sueltas y una sección plegada de completadas.
class TasksView extends ConsumerStatefulWidget {
  const TasksView({super.key, required this.project, this.nextButtonKey});

  final Project project;

  /// Para que el tutorial pueda señalar el botón "¿Qué sigo?".
  final GlobalKey? nextButtonKey;

  @override
  ConsumerState<TasksView> createState() => _TasksViewState();
}

class _TasksViewState extends ConsumerState<TasksView> {
  final Set<String> _expanded = {};
  final Map<String, GlobalKey> _itemKeys = {};
  String? _highlightId;
  Timer? _highlightTimer;
  bool _showDone = false;

  GlobalKey _keyFor(String id) => _itemKeys.putIfAbsent(id, GlobalKey.new);

  @override
  void dispose() {
    _highlightTimer?.cancel();
    super.dispose();
  }

  AppStore? get _store => ref.read(storeProvider);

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

  void _goToNext(List<TaskItem> all) {
    final next = nextPendingTask(all);
    if (next == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('¡No queda nada pendiente! 🎉')),
      );
      return;
    }
    setState(() {
      if (next.parentId != null) _expanded.add(next.parentId!);
      _highlightId = next.id;
    });
    // Esperamos a que se dibuje (la general puede estar abriéndose).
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
      data: (all) => _buildList(all),
    );
  }

  Widget _buildList(List<TaskItem> all) {
    final ids = all.map((t) => t.id).toSet();
    bool isTop(TaskItem t) => t.parentId == null || !ids.contains(t.parentId);
    int byOrder(TaskItem a, TaskItem b) => a.order.compareTo(b.order);

    final top = all.where(isTop).toList()..sort(byOrder);
    final pending = top.where((t) => !t.done).toList();
    final done = top.where((t) => t.done).toList();
    final punctual = all.where((t) => t.isPunctual && !t.draft).toList();
    final doneCount = punctual.where((t) => t.done).length;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: _Header(
            project: widget.project,
            done: doneCount,
            total: punctual.length,
            nextKey: widget.nextButtonKey,
            onNext: () => _goToNext(all),
          ),
        ),
        if (all.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _EmptyTasks(onAdd: () => _openEditor()),
          ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverReorderableList(
            itemCount: pending.length,
            onReorder: (oldIndex, newIndex) {
              final order = pending.map((t) => t.id).toList();
              if (newIndex > oldIndex) newIndex -= 1;
              order.insert(newIndex, order.removeAt(oldIndex));
              // El orden de las completadas va después.
              _store?.reorderTasks(
                widget.project.id,
                [...order, ...done.map((t) => t.id)],
              );
            },
            itemBuilder: (context, i) {
              final t = pending[i];
              return ReorderableDelayedDragStartListener(
                key: ValueKey(t.id),
                index: i,
                child: SlideIn(
                  index: i,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: t.isGeneral
                        ? _generalCard(t, all)
                        : _taskTile(t, all),
                  ),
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
                            padding: const EdgeInsets.only(bottom: 10),
                            child: t.isGeneral
                                ? _generalCard(t, all)
                                : _taskTile(t, all),
                          ),
                      ],
                    ),
            ),
          ),
        ),
        // Espacio para que la barra de abajo no tape la última tarea.
        const SliverToBoxAdapter(child: SizedBox(height: 120)),
      ],
    );
  }

  Widget _generalCard(TaskItem g, List<TaskItem> all) {
    final children = all.where((c) => c.parentId == g.id).toList()
      ..sort((a, b) => a.order.compareTo(b.order));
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
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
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
              borderRadius: BorderRadius.circular(16),
              onTap: () => setState(() {
                open ? _expanded.remove(g.id) : _expanded.add(g.id);
              }),
              onLongPress: null,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 8, 4, 8),
                child: Row(
                  children: [
                    AnimatedRotation(
                      turns: open ? 0.25 : 0,
                      duration: AppDurations.normal,
                      curve: Curves.easeOutBack,
                      child: const Padding(
                        padding: EdgeInsets.all(6),
                        child: Icon(Icons.chevron_right, color: AppColors.gold),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            g.title,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              decoration:
                                  g.done ? TextDecoration.lineThrough : null,
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (g.draft)
                            const _DraftLabel()
                          else
                            _MiniProgress(
                              done: doneKids.length,
                              total: countable,
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Agregar subtarea',
                      icon: const Icon(Icons.add, color: AppColors.blue300),
                      onPressed: () => _openEditor(parentId: g.id),
                    ),
                    IconButton(
                      tooltip: 'Editar',
                      icon: const Icon(Icons.edit_outlined,
                          size: 20, color: AppColors.textMuted),
                      onPressed: () => _openEditor(task: g),
                    ),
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
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                      child: Column(
                        children: [
                          if (children.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: TextButton.icon(
                                onPressed: () => _openEditor(parentId: g.id),
                                icon: const Icon(Icons.add),
                                label: const Text('Agregar la primera subtarea'),
                              ),
                            ),
                          ReorderableListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            buildDefaultDragHandles: false,
                            itemCount: pendingKids.length,
                            onReorder: (oldIndex, newIndex) {
                              final order =
                                  pendingKids.map((t) => t.id).toList();
                              if (newIndex > oldIndex) newIndex -= 1;
                              order.insert(newIndex, order.removeAt(oldIndex));
                              _store?.reorderTasks(
                                widget.project.id,
                                [...order, ...doneKids.map((t) => t.id)],
                              );
                            },
                            itemBuilder: (_, i) {
                              final c = pendingKids[i];
                              return Padding(
                                key: ValueKey(c.id),
                                padding: const EdgeInsets.only(top: 8),
                                child: _taskTile(c, all, dragIndex: i),
                              );
                            },
                          ),
                          for (final c in doneKids)
                            Padding(
                              key: ValueKey('kid-done-${c.id}'),
                              padding: const EdgeInsets.only(top: 8),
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
    final isError = t.kind == TaskKind.error;
    final draft = t.draft;
    final subtitle = isError
        ? (t.happens.isNotEmpty ? t.happens : t.steps)
        : t.description;

    return _Swipeable(
      task: t,
      onToggleDone: () => _toggleDone(t),
      onDelete: () => _delete(t, all),
      child: AnimatedContainer(
        key: _keyFor(t.id),
        duration: AppDurations.normal,
        decoration: BoxDecoration(
          // Borrador: caja oscura y casi transparente, para que se note
          // que la tarea no está terminada.
          color: draft
              ? Colors.black.withValues(alpha: 0.35)
              : AppColors.surfaceHigh.withValues(alpha: t.done ? 0.5 : 1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: highlighted
                ? AppColors.gold
                : draft
                    ? AppColors.textMuted.withValues(alpha: 0.35)
                    : AppColors.kindColor(isError).withValues(alpha: 0.25),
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
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 8, 8),
            child: Row(
              children: [
                if (draft)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Icon(Icons.edit_note,
                        color: AppColors.textMuted, size: 24),
                  )
                else
                  _CheckCircle(done: t.done, onTap: () => _toggleDone(t)),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          KindChip(t.kind),
                          if (draft) ...[
                            const SizedBox(width: 6),
                            const _DraftLabel(),
                          ],
                          if (t.sent) ...[
                            const SizedBox(width: 6),
                            const Tooltip(
                              message: 'Ya se usó en un prompt',
                              child: Icon(Icons.send_rounded,
                                  size: 14, color: AppColors.gold),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        t.title,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontStyle: draft ? FontStyle.italic : null,
                          color: t.done || draft
                              ? AppColors.textMuted
                              : AppColors.text,
                          decoration:
                              t.done ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      if (subtitle.trim().isNotEmpty)
                        Text(
                          subtitle.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
                if (dragIndex != null)
                  ReorderableDragStartListener(
                    index: dragIndex,
                    child: const Padding(
                      padding: EdgeInsets.all(6),
                      child: Icon(Icons.drag_indicator,
                          size: 20, color: AppColors.textMuted),
                    ),
                  ),
              ],
            ),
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
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? AppColors.gold : Colors.transparent,
            border: Border.all(
              color: done ? AppColors.gold : AppColors.textMuted,
              width: 2,
            ),
            boxShadow: done
                ? [
                    BoxShadow(
                      color: AppColors.gold.withValues(alpha: 0.5),
                      blurRadius: 10,
                    ),
                  ]
                : null,
          ),
          child: done
              ? const Icon(Icons.check, size: 16, color: AppColors.background)
              : null,
        ),
      ),
    );
  }
}

class _MiniProgress extends StatelessWidget {
  const _MiniProgress({required this.done, required this.total});
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final value = total == 0 ? 0.0 : done / total;
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: value),
              duration: AppDurations.slow,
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
        const SizedBox(width: 8),
        Text(
          '$done/$total',
          style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.project,
    required this.done,
    required this.total,
    required this.onNext,
    this.nextKey,
  });

  final Project project;
  final int done;
  final int total;
  final VoidCallback onNext;
  final GlobalKey? nextKey;

  @override
  Widget build(BuildContext context) {
    final value = total == 0 ? 0.0 : done / total;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (project.context.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                project.context,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.textMuted),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      total == 0
                          ? 'Sin tareas todavía'
                          : '$done de $total tareas hechas',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: value),
                        duration: const Duration(milliseconds: 900),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, _) => LinearProgressIndicator(
                          value: v,
                          minHeight: 8,
                          backgroundColor: AppColors.border,
                          color: AppColors.blue500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              OutlinedButton.icon(
                key: nextKey,
                onPressed: onNext,
                icon: const Icon(Icons.bolt),
                label: const Text('¿Qué sigo?'),
              ),
            ],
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
            const Icon(Icons.checklist_rtl, size: 64, color: AppColors.blue700),
            const SizedBox(height: 12),
            const Text(
              'Este proyecto no tiene tareas.',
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

class _DraftLabel extends StatelessWidget {
  const _DraftLabel();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.textMuted.withValues(alpha: 0.6)),
      ),
      child: const Text(
        'Borrador · tocá para terminar',
        style: TextStyle(fontSize: 11, color: AppColors.textMuted),
      ),
    );
  }
}
