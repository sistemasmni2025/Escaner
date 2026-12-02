import 'package:escaner/models.dart';
import 'package:escaner/screens/lista_documentos.dart';
import 'package:flutter_test/flutter_test.dart';

String ymd(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

void main() {
  test('días desde y texto del día', () {
    final hoy = DateTime.now();
    expect(diasDesde(ymd(hoy)), 0);
    expect(diasDesde(ymd(hoy.subtract(const Duration(days: 5)))), 5);
    expect(textoDia(ymd(hoy)), startsWith('Hoy, '));
    expect(textoDia(ymd(hoy.subtract(const Duration(days: 1)))), startsWith('Ayer, '));
    expect(textoDia('2026-11-25'), anyOf('Miércoles 25 nov', startsWith('Hoy'), startsWith('Ayer')));
  });

  test('documento del servidor', () {
    final d = DocumentoResumen({
      'folio': 'E1',
      'tipo': 'Pedido a proveedor',
      'crossdock': null,
      'factura': 'F9',
      'pendiente': true,
      'terminado': null,
      'rines': [
        ['R22.5', 45],
        ['Otros', 3]
      ],
    });
    expect(d.esProveedor, isTrue);
    expect(d.esTraspaso, isFalse);
    expect(d.terminado, isFalse);
    expect(d.rines, [('R22.5', 45), ('Otros', 3)]);
    expect(DocumentoResumen({'tipo': 'Pedido a proveedor', 'crossdock': 'CEDIS'}).esProveedor, isFalse);
    expect(DocumentoResumen({'terminado': '2026-11-27T10:00:00'}).terminado, isTrue);
  });
  test("miles con coma como la plataforma", () {
    expect(miles(999), "999");
    expect(miles(1547), "1,547");
    expect(miles(1234567), "1,234,567");
  });
}
