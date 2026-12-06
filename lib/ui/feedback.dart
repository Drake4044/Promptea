import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Muestra un cartel animado en el centro de la pantalla que se cierra solo:
/// - [success] true: círculo verde con un tilde que se dibuja.
/// - [success] false: círculo rojo con una X que se dibuja.
Future<void> showResultFlash(
  BuildContext context, {
  required bool success,
  required String message,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  var closed = false;
  final future = showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cerrar',
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: AppDurations.normal,
    pageBuilder: (_, _, _) => _ResultFlash(success: success, message: message),
    transitionBuilder: (_, animation, _, child) => FadeTransition(
      opacity: animation,
      child: ScaleTransition(
        scale: Tween(begin: 0.6, end: 1.0).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
        ),
        child: child,
      ),
    ),
  ).whenComplete(() => closed = true);

  await Future<void>.delayed(const Duration(milliseconds: 1300));
  if (!closed && navigator.mounted) navigator.pop();
  await future;
}

class _ResultFlash extends StatefulWidget {
  const _ResultFlash({required this.success, required this.message});
  final bool success;
  final String message;

  @override
  State<_ResultFlash> createState() => _ResultFlashState();
}

class _ResultFlashState extends State<_ResultFlash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.success ? AppColors.success : AppColors.danger;
    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 220,
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 22),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: color.withValues(alpha: 0.6)),
            boxShadow: [
              BoxShadow(color: color.withValues(alpha: 0.3), blurRadius: 40),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 110,
                height: 110,
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (_, _) => CustomPaint(
                    painter: _MarkPainter(
                      progress: _c.value,
                      color: color,
                      success: widget.success,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                widget.message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dibuja en orden: un anillo que se expande y desvanece, el círculo
/// que se llena y la marca (tilde o X) trazándose de a poco.
class _MarkPainter extends CustomPainter {
  _MarkPainter({
    required this.progress,
    required this.color,
    required this.success,
  });

  final double progress;
  final Color color;
  final bool success;

  double _segment(double start, double end) =>
      ((progress - start) / (end - start)).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 * 0.78;

    // 1. Onda que sale hacia afuera.
    final wave = _segment(0.0, 0.7);
    if (wave > 0 && wave < 1) {
      canvas.drawCircle(
        center,
        radius * (1 + 0.35 * wave),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = color.withValues(alpha: 0.6 * (1 - wave)),
      );
    }

    // 2. Círculo que crece con rebote.
    final grow = Curves.elasticOut.transform(_segment(0.0, 0.55));
    canvas.drawCircle(
      center,
      radius * grow,
      Paint()..color = color.withValues(alpha: 0.18),
    );
    canvas.drawCircle(
      center,
      radius * grow,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = color,
    );

    // 3. La marca se dibuja trazo a trazo.
    final draw = Curves.easeOutCubic.transform(_segment(0.3, 0.9));
    if (draw == 0) return;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    final r = radius * 0.5;

    if (success) {
      final a = center + Offset(-r * 0.95, 0);
      final b = center + Offset(-r * 0.25, r * 0.7);
      final c = center + Offset(r * 1.0, -r * 0.65);
      final first = (draw / 0.4).clamp(0.0, 1.0);
      final second = ((draw - 0.4) / 0.6).clamp(0.0, 1.0);
      final path = Path()..moveTo(a.dx, a.dy);
      final p1 = Offset.lerp(a, b, first)!;
      path.lineTo(p1.dx, p1.dy);
      if (second > 0) {
        final p2 = Offset.lerp(b, c, second)!;
        path.lineTo(p2.dx, p2.dy);
      }
      canvas.drawPath(path, stroke);
    } else {
      final d = r * 0.8;
      final first = (draw / 0.5).clamp(0.0, 1.0);
      final second = ((draw - 0.5) / 0.5).clamp(0.0, 1.0);
      final a1 = center + Offset(-d, -d);
      final a2 = center + Offset(d, d);
      canvas.drawLine(a1, Offset.lerp(a1, a2, first)!, stroke);
      if (second > 0) {
        final b1 = center + Offset(d, -d);
        final b2 = center + Offset(-d, d);
        canvas.drawLine(b1, Offset.lerp(b1, b2, second)!, stroke);
      }
    }

    // 4. Chispas doradas alrededor al terminar.
    final sparks = _segment(0.6, 1.0);
    if (sparks > 0 && sparks < 1) {
      final paint = Paint()
        ..color = AppColors.gold.withValues(alpha: 1 - sparks);
      for (var i = 0; i < 8; i++) {
        final angle = i * math.pi / 4;
        final dist = radius * (1.05 + 0.3 * sparks);
        canvas.drawCircle(
          center + Offset(math.cos(angle), math.sin(angle)) * dist,
          2.5 * (1 - sparks) + 0.5,
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.progress != progress;
}
