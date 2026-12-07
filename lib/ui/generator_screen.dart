import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/project.dart';
import '../models/task_item.dart';
import '../prompt/prompt_builder.dart';
import '../prompt/prompt_quality.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';
import 'task_editor_screen.dart';
import 'widgets.dart';

/// Elegís tareas, el modo, y la app arma el prompt con tu plantilla.
class GeneratorScreen extends ConsumerStatefulWidget {
  const GeneratorScreen({super.key, required this.project});
  final Project project;

  @override
  ConsumerState<GeneratorScreen> createState() => _GeneratorScreenState();
}

class _GeneratorScreenState extends ConsumerState<GeneratorScreen> {
  final Set<String> _selected = {};
  PromptMode _mode = PromptMode.juntos;
  int _copies = 0;

  /// Al entrar se eligen todas las pendientes y se muestra un aviso breve.
  bool _preselected = false;
  bool _showHint = false;

  void _preselect(List<TaskItem> pending) {
    _preselected = true;
    _selected.addAll(pending.map((t) => t.id));
    if (pending.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _showHint = true);
      Future.delayed(const Duration(milliseconds: 3800), () {
        if (mounted) setState(() => _showHint = false);
      });
    });
  }

  Future<void> _copy(String prompt, List<TaskItem> used) async {
    await Clipboard.setData(ClipboardData(text: prompt));
    setState(() => _copies++);
    await ref
        .read(storeProvider)
        ?.markSent(widget.project.id, used.map((t) => t.id).toList());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('¡Copiado! Las tareas quedaron como prompteadas.'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final project = ref.watch(projectsProvider).value?.firstWhere(
              (p) => p.id == widget.project.id,
              orElse: () => widget.project,
            ) ??
        widget.project;
    final all = ref.watch(tasksProvider(project.id)).value ?? const [];
    final ordered = orderedTasks(all);
    final byId = {for (final t in all) t.id: t};

    // Solo se eligen tareas puntuales pendientes (los borradores no).
    final pending = ordered
        .where((t) => t.isPunctual && !t.done && !t.draft)
        .toList();
    if (!_preselected && ref.watch(tasksProvider(project.id)).hasValue) {
      _preselect(pending);
    }
    final chosen = pending.where((t) => _selected.contains(t.id)).toList();
    final generals = <TaskItem>[];
    for (final t in chosen) {
      final g = t.parentId == null ? null : byId[t.parentId];
      if (g != null && !generals.contains(g)) generals.add(g);
    }

    final prompt = buildPrompt(
      mode: _mode,
      projectContext: project.context,
      generals: generals,
      tasks: chosen,
    );
    final warnings = checkQuality(
      projectContext: project.context,
      tasks: chosen,
    );

    // Arma la lista para elegir: generales con sus subtareas pendientes.
    final rows = <Widget>[];
    var index = 0;
    for (final t in ordered) {
      if (t.done || t.draft) continue;
      if (t.isGeneral) {
        final kids = pending.where((k) => k.parentId == t.id).toList();
        if (kids.isEmpty) continue;
        final picked = kids.where((k) => _selected.contains(k.id)).length;
        rows.add(SlideIn(
          index: index++,
          child: CheckboxListTile(
            tristate: true,
            value: picked == 0 ? false : (picked == kids.length ? true : null),
            onChanged: (_) => setState(() {
              if (picked == kids.length) {
                _selected.removeAll(kids.map((k) => k.id));
              } else {
                _selected.addAll(kids.map((k) => k.id));
              }
            }),
            title: Text(
              t.title,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text('${kids.length} pendientes'),
            activeColor: AppColors.gold,
            checkColor: AppColors.background,
            controlAffinity: ListTileControlAffinity.leading,
          ),
        ));
      } else {
        final parent = t.parentId == null ? null : byId[t.parentId];
        if (parent != null && parent.done) continue;
        rows.add(SlideIn(
          index: index++,
          child: Padding(
            padding: EdgeInsets.only(left: parent == null ? 0 : 28),
            child: CheckboxListTile(
              value: _selected.contains(t.id),
              onChanged: (v) => setState(() {
                v == true ? _selected.add(t.id) : _selected.remove(t.id);
              }),
              title: Text(t.title),
              secondary: KindChip(t.kind),
              activeColor: AppColors.gold,
              checkColor: AppColors.background,
              controlAffinity: ListTileControlAffinity.leading,
              dense: true,
            ),
          ),
        ));
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text('Prompt · ${project.name}')),
      body: AnimatedBackdrop(
        child: Stack(
          children: [
            ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            const SectionLabel('1. Elegí el modo'),
            const SizedBox(height: 10),
            SegmentedButton<PromptMode>(
              segments: const [
                ButtonSegment(
                  value: PromptMode.solo,
                  label: Text('Solo'),
                  icon: Icon(Icons.person_outline),
                ),
                ButtonSegment(
                  value: PromptMode.juntos,
                  label: Text('Juntos'),
                  icon: Icon(Icons.groups_outlined),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: (s) => setState(() => _mode = s.first),
              style: SegmentedButton.styleFrom(
                selectedBackgroundColor: AppColors.blue700,
                selectedForegroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                const Expanded(child: SectionLabel('2. Elegí las tareas')),
                TextButton(
                  onPressed: () => setState(() {
                    if (_selected.length == pending.length) {
                      _selected.clear();
                    } else {
                      _selected.addAll(pending.map((t) => t.id));
                    }
                  }),
                  child: Text(
                    _selected.length == pending.length && pending.isNotEmpty
                        ? 'Ninguna'
                        : 'Todas',
                  ),
                ),
              ],
            ),
            if (pending.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'No hay tareas pendientes en este proyecto.',
                  style: TextStyle(color: AppColors.textMuted),
                ),
              ),
            ...rows,
            const SizedBox(height: 22),
            const SectionLabel('3. Revisá y copiá'),
            const SizedBox(height: 10),
            AnimatedSize(
              duration: AppDurations.normal,
              alignment: Alignment.topCenter,
              child: Column(
                children: [
                  for (final w in warnings)
                    _WarningTile(
                      warning: w,
                      onTap: w.taskId == null || byId[w.taskId] == null
                          ? null
                          : () => Navigator.of(context).push(slideRoute(
                                TaskEditorScreen(
                                  project: project,
                                  task: byId[w.taskId],
                                ),
                              )),
                    ),
                  if (chosen.isNotEmpty && warnings.isEmpty)
                    const _QualityOk(),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppColors.goldDeep.withValues(alpha: 0.7),
                ),
              ),
              child: AnimatedSwitcher(
                duration: AppDurations.normal,
                child: chosen.isEmpty
                    ? const Text(
                        'Elegí al menos una tarea para armar el prompt.',
                        key: ValueKey('empty'),
                        style: TextStyle(color: AppColors.textMuted),
                      )
                    : _TypewriterText(prompt, key: const ValueKey('prompt')),
              ),
            ),
            const SizedBox(height: 16),
            Pressable(
              child: GoldShimmer(
              trigger: _copies,
              child: SizedBox(
                height: 54,
                child: FilledButton.icon(
                  onPressed: chosen.isEmpty ? null : () => _copy(prompt, chosen),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.blue500,
                    side: const BorderSide(color: AppColors.gold),
                  ),
                  icon: const Icon(Icons.copy_rounded),
                  label: Text(
                    chosen.isEmpty
                        ? 'Copiar prompt'
                        : 'Copiar prompt (${chosen.length} '
                            '${chosen.length == 1 ? 'tarea' : 'tareas'})',
                  ),
                ),
              ),
            ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Al copiar, las tareas quedan como prompteadas (casi '
              'completadas). Las completás vos cuando estén hechas.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
          ],
        ),
            // Aviso breve que baja desde arriba y se va solo.
            Positioned(
              left: 16,
              right: 16,
              top: 8,
              child: IgnorePointer(
                ignoring: !_showHint,
                child: AnimatedSlide(
                  offset: _showHint ? Offset.zero : const Offset(0, -1.5),
                  duration: AppDurations.slow,
                  curve: Curves.easeOutBack,
                  child: AnimatedOpacity(
                    opacity: _showHint ? 1 : 0,
                    duration: AppDurations.normal,
                    child: GestureDetector(
                      onTap: () => setState(() => _showHint = false),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceHigh,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.gold),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.gold.withValues(alpha: 0.25),
                              blurRadius: 20,
                            ),
                          ],
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.touch_app_outlined,
                                color: AppColors.gold),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Elegí las tareas que querés incluir en el '
                                'prompt. Ya están todas marcadas.',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// El prompt se "escribe" de a poco cada vez que cambia.
class _TypewriterText extends StatelessWidget {
  const _TypewriterText(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final ms = (text.length * 4).clamp(250, 900);
    return TweenAnimationBuilder<int>(
      key: ValueKey(text),
      tween: IntTween(begin: 0, end: text.length),
      duration: Duration(milliseconds: ms),
      curve: Curves.easeOut,
      builder: (_, n, _) => SelectableText(
        text.substring(0, n),
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 13.5,
          height: 1.5,
          color: AppColors.blue100,
        ),
      ),
    );
  }
}

class _WarningTile extends StatelessWidget {
  const _WarningTile({required this.warning, this.onTap});
  final QualityWarning warning;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.gold.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(Icons.tips_and_updates_outlined,
                    color: AppColors.gold, size: 20),
                const SizedBox(width: 10),
                Expanded(child: Text(warning.toString())),
                if (onTap != null)
                  const Icon(Icons.chevron_right, color: AppColors.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QualityOk extends StatelessWidget {
  const _QualityOk();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Row(
        children: [
          Icon(Icons.verified_outlined, color: AppColors.success, size: 20),
          SizedBox(width: 10),
          Expanded(child: Text('El prompt está claro y completo.')),
        ],
      ),
    );
  }
}
