import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:promptea/ui/widgets.dart';

void main() {
  // Regresión: con tamaño 0 (primer cuadro al abrir la app en Android)
  // el fondo aurora entraba en un ciclo infinito y la app se congelaba.
  testWidgets('el fondo se dibuja aunque mida 0 × 0', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 0,
            height: 0,
            child: AnimatedBackdrop(child: SizedBox.shrink()),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('el fondo se dibuja con un ancho normal', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: AnimatedBackdrop(child: SizedBox.shrink()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });
}
