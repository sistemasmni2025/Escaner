import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:escaner/main.dart';

void main() {
  testWidgets('Search Screen initial state smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const MyApp());

    // Verify brand and header text are shown
    expect(find.text('MULTILLANTAS NIETO'), findsOneWidget);
    expect(find.text('Control de Existencias'), findsOneWidget);
    expect(find.text('Lector Zebra TC21 Activo'), findsOneWidget);
    expect(find.text('Listo para Escanear'), findsOneWidget);

    // Verify manual input field is hidden initially
    expect(find.byType(TextField), findsNothing);

    // Tap the 'Ingresar código manual' text button
    await tester.tap(find.text('Ingresar código manual'));
    await tester.pump();

    // Verify manual input field is now shown
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Buscar Referencia / Producto'), findsOneWidget);
  });
}
