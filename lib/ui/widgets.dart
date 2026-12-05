import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/task_item.dart';
import '../theme/app_theme.dart';

/// Transición entre pantallas: la nueva entra deslizándose desde la derecha
/// con un leve desvanecido.
Route<T> slideRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: AppDurations.slow,
    reverseTransitionDuration: AppDurations.normal,
    pageBuilder: (_, _, _) => page,
    transitionsBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween(begin: const Offset(0.25, 0), end: Offset.zero)
              .animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Fondo animado: manchas de luz azul que se mueven lento y
/// pequeños destellos dorados.
class AnimatedBackdrop extends StatefulWidget {
  const AnimatedBackdrop({super.key, required this.child});
  final Widget child;

  @override
  State<AnimatedBackdrop> createState() => _AnimatedBackdropState();
}

class _AnimatedBackdropState extends State<AnimatedBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, _) => CustomPaint(painter: _BackdropPainter(_c.value)),
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _BackdropPainter extends CustomPainter {
  _BackdropPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.background);
    final a = t * 2 * math.pi;
    void blob(double cx, double cy, double r, Color color) {
      final center = Offset(cx * size.width, cy * size.height);
      final radius = r * size.shortestSide;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }

    blob(0.15 + 0.08 * math.sin(a), 0.12 + 0.05 * math.cos(a),
        0.9, AppColors.blue900.withValues(alpha: 0.55));
    blob(0.9 + 0.06 * math.cos(a * 0.7), 0.55 + 0.08 * math.sin(a),
        0.7, AppColors.blue700.withValues(alpha: 0.28));
    blob(0.4 + 0.1 * math.sin(a * 0.5), 1.0, 0.6,
        AppColors.blue500.withValues(alpha: 0.12));

    // Destellos dorados que titilan.
    final sparkle = Paint()..color = AppColors.gold;
    for (var i = 0; i < 14; i++) {
      final seed = i * 97.0;
      final x = (math.sin(seed) * 0.5 + 0.5) * size.width;
      final y = (math.cos(seed * 1.3) * 0.5 + 0.5) * size.height;
      final glow = (math.sin(a * 3 + seed) * 0.5 + 0.5);
      sparkle.color = AppColors.gold.withValues(alpha: 0.08 + 0.35 * glow);
      canvas.drawCircle(Offset(x, y), 0.6 + 1.2 * glow, sparkle);
    }
  }

  @override
  bool shouldRepaint(_BackdropPainter old) => old.t != t;
}

/// Hace entrar a su hijo deslizándose desde abajo, con un retraso según
/// su posición en la lista (efecto cascada).
class SlideIn extends StatefulWidget {
  const SlideIn({
    super.key,
    required this.child,
    this.index = 0,
    this.offset = const Offset(0, 0.18),
  });

  final Widget child;
  final int index;
  final Offset offset;

  @override
  State<SlideIn> createState() => _SlideInState();
}

class _SlideInState extends State<SlideIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: AppDurations.slow);

  @override
  void initState() {
    super.initState();
    final delay = Duration(milliseconds: 45 * math.min(widget.index, 10));
    Future.delayed(delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(parent: _c, curve: Curves.easeOutBack);
    final fade = CurvedAnimation(parent: _c, curve: Curves.easeOut);
    return FadeTransition(
      opacity: fade,
      child: SlideTransition(
        position: Tween(begin: widget.offset, end: Offset.zero).animate(curved),
        child: widget.child,
      ),
    );
  }
}

/// Un brillo dorado que recorre a su hijo cada vez que cambia [trigger].
class GoldShimmer extends StatefulWidget {
  const GoldShimmer({super.key, required this.trigger, required this.child});
  final int trigger;
  final Widget child;

  @override
  State<GoldShimmer> createState() => _GoldShimmerState();
}

class _GoldShimmerState extends State<GoldShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didUpdateWidget(GoldShimmer old) {
    super.didUpdateWidget(old);
    if (old.trigger != widget.trigger) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (_, child) {
        if (!_c.isAnimating) return child!;
        final p = _c.value;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (rect) => LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              Colors.transparent,
              AppColors.gold.withValues(alpha: 0.85),
              Colors.transparent,
            ],
            stops: [
              (p - 0.25).clamp(0.0, 1.0),
              p.clamp(0.0, 1.0),
              (p + 0.25).clamp(0.0, 1.0),
            ],
          ).createShader(rect),
          child: child,
        );
      },
    );
  }
}

/// Logo de Promptea: una "P" con aro dorado que late suave.
class PrompteaLogo extends StatefulWidget {
  const PrompteaLogo({super.key, this.size = 88});
  final double size;

  @override
  State<PrompteaLogo> createState() => _PrompteaLogoState();
}

class _PrompteaLogoState extends State<PrompteaLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Container(
        width: s,
        height: s,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.blue500, AppColors.blue900],
          ),
          border: Border.all(color: AppColors.gold, width: 2),
          boxShadow: [
            BoxShadow(
              color: AppColors.gold.withValues(alpha: 0.15 + 0.3 * _c.value),
              blurRadius: 18 + 14 * _c.value,
            ),
            BoxShadow(
              color: AppColors.blue500.withValues(alpha: 0.35),
              blurRadius: 40,
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Text(
          'P',
          style: TextStyle(
            fontSize: s * 0.5,
            fontWeight: FontWeight.w800,
            color: Colors.white,
            height: 1,
          ),
        ),
      ),
    );
  }
}

/// Etiqueta del tipo de tarea: Cambio (azul), Error (dorado), General.
class KindChip extends StatelessWidget {
  const KindChip(this.kind, {super.key});
  final TaskKind kind;

  @override
  Widget build(BuildContext context) {
    final color = switch (kind) {
      TaskKind.general => AppColors.textMuted,
      TaskKind.change => AppColors.blue300,
      TaskKind.error => AppColors.gold,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        kind.label,
        style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Título de sección con un detalle dorado a la izquierda.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 3,
          height: 14,
          decoration: BoxDecoration(
            color: AppColors.gold,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          text.toUpperCase(),
          style: const TextStyle(
            fontSize: 12,
            letterSpacing: 1.2,
            color: AppColors.textMuted,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
