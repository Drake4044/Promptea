import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Animación de entrada al abrir la app.
///
/// Arranca igual que la pantalla de carga nativa (logo en el centro sobre
/// el fondo de la app). Después:
/// 1. el logo late con un brillo dorado,
/// 2. hace zoom hacia la parte azul oscura de la placa, hasta que ese azul
///    cubre toda la pantalla,
/// 3. el azul se funde con el fondo de la app y se desvanece.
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
    duration: const Duration(milliseconds: 2100),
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
                final pulse = math.sin(_part(0, 0.25) * math.pi); // latido
                // Zoom: arranca suave y acelera (como entrar en el logo).
                final zoom = _part(0.2, 0.72, Curves.easeInCubic);
                final scale = 1 + 0.06 * pulse + 59 * zoom;
                // Red de seguridad: al final del zoom, azul parejo en toda
                // la pantalla (por si la placa no llega a cubrir un borde).
                final cover = _part(0.6, 0.72);
                final fadeOut = _part(0.74, 1, Curves.easeOut);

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
                        Transform.scale(
                          scale: scale,
                          // Punto azul oscuro de la placa (debajo de los
                          // símbolos): el zoom entra por ahí.
                          alignment: const Alignment(-0.14, 0.63),
                          child: Container(
                            width: 150,
                            height: 150,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.gold.withValues(
                                    alpha: (0.1 + 0.35 * pulse) * (1 - zoom),
                                  ),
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
                        Positioned.fill(
                          child: Opacity(
                            opacity: cover,
                            child: const ColoredBox(color: AppColors.blue900),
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
