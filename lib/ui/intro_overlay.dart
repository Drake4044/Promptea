import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Animación de entrada al abrir la app.
///
/// Arranca igual que la pantalla de carga nativa (logo en el centro sobre
/// el fondo de la app), así el paso no se nota. Después:
/// 1. el logo late con un brillo dorado,
/// 2. crece mientras un círculo azul oscuro (el de las ondas del fondo)
///    se expande hasta cubrir toda la pantalla,
/// 3. el azul se desvanece y queda la app.
class IntroOverlay extends StatefulWidget {
  const IntroOverlay({super.key, required this.child});
  final Widget child;

  @override
  State<IntroOverlay> createState() => _IntroOverlayState();
}

class _IntroOverlayState extends State<IntroOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  );
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(() {
      if (mounted) setState(() => _done = true);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Avance (0 a 1) de un tramo de la animación.
  double _part(double start, double end, [Curve curve = Curves.linear]) =>
      curve.transform(((_c.value - start) / (end - start)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (!_done)
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, _) {
                final size = MediaQuery.sizeOf(context);
                final diagonal =
                    math.sqrt(size.width * size.width + size.height * size.height);
                final pulse = math.sin(_part(0, 0.35) * math.pi); // latido
                final grow = _part(0.35, 0.75, Curves.easeInCubic);
                final fadeOut = _part(0.75, 1, Curves.easeOut);
                final logoSize = 150.0 * (1 + 0.08 * pulse + 1.6 * grow);

                return IgnorePointer(
                  ignoring: fadeOut > 0.5,
                  child: Opacity(
                    opacity: 1 - fadeOut,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const Positioned.fill(
                          child: ColoredBox(color: AppColors.background),
                        ),
                        // Círculo azul que crece hasta cubrir la pantalla.
                        Container(
                          width: diagonal * grow,
                          height: diagonal * grow,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.blue900,
                          ),
                        ),
                        Opacity(
                          opacity: (1 - grow * 1.3).clamp(0.0, 1.0),
                          child: Container(
                            width: logoSize,
                            height: logoSize,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.gold
                                      .withValues(alpha: 0.1 + 0.35 * pulse),
                                  blurRadius: 40 + 30 * pulse,
                                ),
                              ],
                            ),
                            child: Image.asset(
                              'assets/branding/logo.png',
                              filterQuality: FilterQuality.medium,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}
