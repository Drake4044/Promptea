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
    // Sin tamaño no hay nada que dibujar (y el paso del ciclo de abajo
    // sería 0: la app se congelaría).
    if (size.width < 1 || size.height < 1) return;
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.background);
    final a = t * 2 * math.pi;
    final w = size.width;
    final h = size.height;

    // Aurora: tres ondas de azul que se mezclan y se mueven lento.
    void wave(double baseY, double amp, double phase, double speed,
        Color color, double thickness) {
      final path = Path()..moveTo(0, h);
      // 25 puntos fijos: el ciclo siempre termina, mida lo que mida.
      for (var i = 0; i <= 24; i++) {
        final x = w * i / 24;
        final y = baseY * h +
            amp * h * math.sin(i / 24 * 2 * math.pi + a * speed + phase);
        path.lineTo(x, y);
      }
      path
        ..lineTo(w, h)
        ..close();
      final top = (baseY - amp) * h;
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color, color.withValues(alpha: 0)],
          ).createShader(Rect.fromLTWH(0, top, w, thickness * h)),
      );
    }

    wave(0.18, 0.05, 0, 1, AppColors.blue900.withValues(alpha: 0.55), 0.5);
    wave(0.42, 0.06, 2.1, -1, AppColors.blue700.withValues(alpha: 0.22), 0.45);
    wave(0.7, 0.05, 4.2, 2, AppColors.blue500.withValues(alpha: 0.12), 0.4);

    // Destellos dorados que titilan.
    final sparkle = Paint();
    for (var i = 0; i < 14; i++) {
      final seed = i * 97.0;
      final x = (math.sin(seed) * 0.5 + 0.5) * w;
      final y = (math.cos(seed * 1.3) * 0.5 + 0.5) * h;
      final glow = (math.sin(a * 3 + seed) * 0.5 + 0.5);
      sparkle.color = AppColors.gold.withValues(alpha: 0.08 + 0.35 * glow);
      canvas.drawCircle(Offset(x, y), 0.6 + 1.2 * glow, sparkle);
    }
  }

  @override
  bool shouldRepaint(_BackdropPainter old) => old.t != t;
}

/// Estilos de entrada de un elemento.
/// - [rise]: sube desde abajo con rebote.
/// - [pop]: aparece creciendo de 90% a 100%.
/// - [slideRight]: entra deslizándose desde la derecha.
enum EntryStyle { rise, pop, slideRight }

/// Hace entrar a su hijo con una animación, con un retraso según su
/// posición en la lista (efecto cascada). Con [animate] en false aparece
/// directo (por ejemplo, la copia de una tarea que se está arrastrando).
class SlideIn extends StatefulWidget {
  const SlideIn({
    super.key,
    required this.child,
    this.index = 0,
    this.offset = const Offset(0, 0.18),
    this.style = EntryStyle.rise,
    this.animate = true,
  });

  final Widget child;
  final int index;
  final Offset offset;
  final EntryStyle style;
  final bool animate;

  @override
  State<SlideIn> createState() => _SlideInState();
}

class _SlideInState extends State<SlideIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: AppDurations.slow,
    value: widget.animate ? 0 : 1,
  );

  @override
  void initState() {
    super.initState();
    if (!widget.animate) return;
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
    final fade = CurvedAnimation(parent: _c, curve: Curves.easeOut);
    final Widget moved = switch (widget.style) {
      EntryStyle.pop => ScaleTransition(
          scale: Tween(begin: 0.9, end: 1.0).animate(
            CurvedAnimation(parent: _c, curve: Curves.easeOutBack),
          ),
          child: widget.child,
        ),
      EntryStyle.slideRight => SlideTransition(
          position: Tween(begin: const Offset(0.45, 0), end: Offset.zero)
              .animate(CurvedAnimation(parent: _c, curve: Curves.easeOutCubic)),
          child: widget.child,
        ),
      EntryStyle.rise => SlideTransition(
          position: Tween(begin: widget.offset, end: Offset.zero)
              .animate(CurvedAnimation(parent: _c, curve: Curves.easeOutBack)),
          child: widget.child,
        ),
    };
    return FadeTransition(opacity: fade, child: moved);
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

/// Al tocarlo se achica un poco y vuelve con rebote.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child});
  final Widget child;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? 0.92 : 1,
        duration: _down ? AppDurations.fast : AppDurations.normal,
        curve: _down ? Curves.easeOut : Curves.elasticOut,
        child: widget.child,
      ),
    );
  }
}

/// Texto que se tacha con una línea que se dibuja de izquierda a derecha.
class StrikeText extends StatelessWidget {
  const StrikeText(
    this.text, {
    super.key,
    required this.style,
    required this.struck,
    this.maxLines = 2,
  });

  final String text;
  final TextStyle style;
  final bool struck;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: struck ? 1.0 : 0.0),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      builder: (_, progress, _) => CustomPaint(
        foregroundPainter: progress == 0
            ? null
            : _StrikePainter(
                text: text,
                style: style,
                progress: progress,
                maxLines: maxLines,
                direction: Directionality.of(context),
              ),
        child: Text(
          text,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      ),
    );
  }
}

class _StrikePainter extends CustomPainter {
  _StrikePainter({
    required this.text,
    required this.style,
    required this.progress,
    required this.maxLines,
    required this.direction,
  });

  final String text;
  final TextStyle style;
  final double progress;
  final int maxLines;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      maxLines: maxLines,
      ellipsis: '…',
      textDirection: direction,
    )..layout(maxWidth: size.width);
    final lines = tp.computeLineMetrics();
    final total = lines.fold<double>(0, (sum, l) => sum + l.width);
    var remaining = total * progress;
    final paint = Paint()
      ..color = (style.color ?? AppColors.textMuted)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (final l in lines) {
      if (remaining <= 0) break;
      final len = math.min(remaining, l.width);
      final y = l.baseline - l.ascent * 0.32;
      canvas.drawLine(Offset(l.left, y), Offset(l.left + len, y), paint);
      remaining -= len;
    }
  }

  @override
  bool shouldRepaint(_StrikePainter old) =>
      old.progress != progress || old.text != text;
}

/// Chispas doradas que salen del centro una vez (al completar una tarea).
class SparkBurst extends StatefulWidget {
  const SparkBurst({super.key, required this.trigger, required this.child});

  /// Cada vez que pasa de false a true, se disparan las chispas.
  final bool trigger;
  final Widget child;

  @override
  State<SparkBurst> createState() => _SparkBurstState();
}

class _SparkBurstState extends State<SparkBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );

  @override
  void didUpdateWidget(SparkBurst old) {
    super.didUpdateWidget(old);
    if (!old.trigger && widget.trigger) _c.forward(from: 0);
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
      builder: (_, child) => CustomPaint(
        foregroundPainter:
            _c.isAnimating ? _SparkPainter(_c.value) : null,
        child: child,
      ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final eased = Curves.easeOutCubic.transform(t);
    final paint = Paint()..color = AppColors.gold.withValues(alpha: 1 - t);
    for (var i = 0; i < 10; i++) {
      final angle = i * math.pi / 5 + 0.3;
      final dist = 6 + 22 * eased * (i.isEven ? 1 : 0.7);
      canvas.drawCircle(
        center + Offset(math.cos(angle), math.sin(angle)) * dist,
        2.2 * (1 - t) + 0.4,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.t != t;
}

/// Barra de avance que, al subir, deja un destello dorado en la punta.
class GlowProgress extends StatefulWidget {
  const GlowProgress({super.key, required this.value});
  final double value;

  @override
  State<GlowProgress> createState() => _GlowProgressState();
}

class _GlowProgressState extends State<GlowProgress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didUpdateWidget(GlowProgress old) {
    super.didUpdateWidget(old);
    if (widget.value > old.value) _glow.forward(from: 0);
  }

  @override
  void dispose() {
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: widget.value.clamp(0.0, 1.0)),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => AnimatedBuilder(
        animation: _glow,
        builder: (_, _) {
          final g = _glow.isAnimating ? math.sin(_glow.value * math.pi) : 0.0;
          return SizedBox(
            height: 12,
            child: LayoutBuilder(
              builder: (_, box) {
                final x = box.maxWidth * v;
                return Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.centerLeft,
                  children: [
                    Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.border,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    Container(
                      width: x,
                      height: 4,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        gradient: const LinearGradient(
                          colors: [AppColors.blue500, AppColors.gold],
                        ),
                      ),
                    ),
                    if (v > 0)
                      Positioned(
                        left: x - 5,
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.gold,
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.gold
                                    .withValues(alpha: 0.3 + 0.6 * g),
                                blurRadius: 6 + 14 * g,
                                spreadRadius: 1 + 3 * g,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}
