import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/app_store.dart';
import '../models/project.dart';
import '../models/task_item.dart';
import '../theme/app_theme.dart';

const _seenKey = 'promptea.tutorialSeen';

Future<bool> tutorialSeen() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getBool(_seenKey) ?? false;
}

Future<void> markTutorialSeen() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_seenKey, true);
}

/// Crea un proyecto de ejemplo con una general, un cambio y un error,
/// para que el tutorial tenga algo que mostrar. Devuelve su id.
Future<String> createSampleProject(AppStore store, {int order = 0}) async {
  final project = Project(
    id: newId(),
    name: 'Mi primer proyecto',
    context: 'App de ejemplo para aprender a usar Promptea',
    order: order,
  );
  await store.saveProject(project);

  final general = TaskItem(
    id: newId(),
    projectId: project.id,
    kind: TaskKind.general,
    title: 'Pantalla de inicio',
    order: 0,
  );
  await store.saveTask(general);
  await store.saveTask(TaskItem(
    id: newId(),
    projectId: project.id,
    parentId: general.id,
    kind: TaskKind.change,
    title: 'Botón Empezar más grande',
    description: 'Que el botón "Empezar" ocupe todo el ancho de la pantalla.',
    details: 'Botón azul con borde dorado',
    order: 0,
  ));
  await store.saveTask(TaskItem(
    id: newId(),
    projectId: project.id,
    parentId: general.id,
    kind: TaskKind.error,
    title: 'Se cierra al volver atrás',
    steps: 'abro la app → toco Empezar → vuelvo atrás',
    happens: 'la app se cierra (segundo 0:03 del video)',
    should: 'volver a la pantalla de inicio',
    captures: const ['video del error'],
    order: 1,
  ));
  await store.saveTask(TaskItem(
    id: newId(),
    projectId: project.id,
    kind: TaskKind.change,
    title: 'Cambiar el ícono de la app',
    description: 'Usar un ícono azul con una "P" dorada.',
    order: 1,
  ));
  return project.id;
}

/// Un paso del tutorial: qué señalar y qué decir.
class TutorialStep {
  const TutorialStep({required this.title, required this.text, this.target});
  final GlobalKey? target;
  final String title;
  final String text;
}

/// Oscurece la pantalla, deja un "foco" sobre el elemento señalado y
/// muestra un globo con la explicación.
class TutorialOverlay extends StatefulWidget {
  const TutorialOverlay({
    super.key,
    required this.steps,
    required this.onFinish,
  });

  final List<TutorialStep> steps;
  final VoidCallback onFinish;

  @override
  State<TutorialOverlay> createState() => _TutorialOverlayState();
}

class _TutorialOverlayState extends State<TutorialOverlay> {
  int _step = 0;

  @override
  void initState() {
    super.initState();
    // En el primer cuadro todavía no sabemos dónde está cada elemento.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  Rect? _targetRect() {
    final ctx = widget.steps[_step].target?.currentContext;
    final box = ctx?.findRenderObject() as RenderBox?;
    final overlay = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || overlay == null) return null;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    return (topLeft & box.size).inflate(8);
  }

  void _next() {
    if (_step == widget.steps.length - 1) {
      widget.onFinish();
    } else {
      setState(() => _step++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.steps[_step];
    final rect = _targetRect();
    final size = MediaQuery.sizeOf(context);
    // El globo va abajo del foco si hay lugar; si no, arriba.
    // Si el foco es muy grande (la lista entera), va abajo de todo.
    final big = rect != null && rect.height > size.height * 0.5;
    final below = rect == null || rect.center.dy < size.height * 0.55;
    double? top;
    double? bottom;
    if (rect == null) {
      top = size.height * 0.35;
    } else if (big) {
      bottom = 32;
    } else if (below) {
      top = rect.bottom + 16;
    } else {
      bottom = size.height - rect.top + 16;
    }
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: _next,
            child: TweenAnimationBuilder<Rect?>(
              tween: RectTween(end: rect),
              duration: AppDurations.slow,
              curve: Curves.easeOutCubic,
              builder: (_, r, _) =>
                  CustomPaint(painter: _SpotlightPainter(r)),
            ),
          ),
        ),
        AnimatedPositioned(
          duration: AppDurations.slow,
          curve: Curves.easeOutCubic,
          left: 20,
          right: 20,
          top: top,
          bottom: bottom,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AnimatedSwitcher(
                duration: AppDurations.normal,
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(0.15, 0),
                      end: Offset.zero,
                    ).animate(anim),
                    child: child,
                  ),
                ),
                child: _Bubble(
                  key: ValueKey(_step),
                  step: step,
                  index: _step,
                  total: widget.steps.length,
                  onNext: _next,
                  onSkip: widget.onFinish,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    super.key,
    required this.step,
    required this.index,
    required this.total,
    required this.onNext,
    required this.onSkip,
  });

  final TutorialStep step;
  final int index;
  final int total;
  final VoidCallback onNext;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final last = index == total - 1;
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.gold),
          boxShadow: [
            BoxShadow(
              color: AppColors.gold.withValues(alpha: 0.25),
              blurRadius: 24,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Paso ${index + 1} de $total',
              style: const TextStyle(color: AppColors.gold, fontSize: 12),
            ),
            const SizedBox(height: 6),
            Text(
              step.title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(step.text, style: const TextStyle(height: 1.4)),
            const SizedBox(height: 14),
            Row(
              children: [
                if (!last)
                  TextButton(onPressed: onSkip, child: const Text('Saltear')),
                const Spacer(),
                FilledButton(
                  onPressed: onNext,
                  child: Text(last ? '¡Listo!' : 'Siguiente'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SpotlightPainter extends CustomPainter {
  _SpotlightPainter(this.hole);
  final Rect? hole;

  @override
  void paint(Canvas canvas, Size size) {
    final dim = Paint()..color = Colors.black.withValues(alpha: 0.72);
    final full = Path()..addRect(Offset.zero & size);
    if (hole == null) {
      canvas.drawPath(full, dim);
      return;
    }
    final rr = RRect.fromRectAndRadius(hole!, const Radius.circular(16));
    canvas.drawPath(
      Path.combine(PathOperation.difference, full, Path()..addRRect(rr)),
      dim,
    );
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AppColors.gold,
    );
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) => old.hole != hole;
}
