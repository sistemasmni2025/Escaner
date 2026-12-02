import 'package:escaner/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final lineas = [
    Linea({'clave': 'LL-0001', 'mspn': '', 'esperado': 2}),
    Linea({'clave': 'MICH205', 'mspn': '12345', 'esperado': 4}),
    Linea({'clave': 'BRI-900', 'mspn': 'AB-9876543', 'esperado': 1}),
    Linea({'clave': 'COR16', 'mspn': '16', 'esperado': 1}),
  ];
  String? m(String s) => matchLinea(s, lineas)?.clave;

  test('clave exacta, sin importar mayúsculas, espacios ni guiones', () {
    expect(m('ll 0001'), 'LL-0001');
    expect(m('MICH205'), 'MICH205');
  });

  test('MSPN exacto', () => expect(m('ab9876543'), 'BRI-900'));

  test('escaneo contiene MSPN de 5 o más', () {
    expect(m('0001234500'), 'MICH205');
    expect(m('XX16XX'), isNull); // MSPN "16" es muy corto para buscarlo dentro
  });

  test('MSPN contiene escaneo', () => expect(m('9876543'), 'BRI-900'));

  test('escaneo corto no casa por contener', () => expect(m('98'), isNull));

  test('MSPN corto solo exacto', () => expect(m('16'), 'COR16'));

  test('sin coincidencia o vacío', () {
    expect(m('ZZZ'), isNull);
    expect(m('  '), isNull);
  });
}
