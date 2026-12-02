import 'package:escaner/models.dart';
import 'package:escaner/screens/cotejo.dart';
import 'package:escaner/theme.dart';
import 'package:escaner/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('resultado → tono → color', () {
    expect(tonoDeResultado('ok'), Tono.ok);
    expect(tonoDeResultado('sobra'), Tono.aviso);
    for (final r in ['fuera', 'error', 'no_reconocido', null, 'raro']) {
      expect(tonoDeResultado(r), Tono.error, reason: '$r');
    }
    expect(colorTono(Tono.ok), verde);
    expect(colorTono(Tono.aviso), ambar);
    expect(colorTono(Tono.error), rojo);
  });

  test('texto de placa como la señal en piso', () {
    expect(textoPlaca('Zona J, lote 3'), 'ZONA J · LOTE 03');
    expect(textoPlaca('Zona K, lote 12'), 'ZONA K · LOTE 12');
    expect(textoPlaca('Embarque'), 'EMBARQUE');
  });

  const art = {'clave': 'MAU-959', 'medida': '235/65R18', 'desc': 'PRIMACY 5', 'marca': 'Michelin'};

  test('placa de entrada: destino o sin lugar', () {
    expect(
        placaDeEscaneo('entrada', {
          'resultado': 'ok',
          'articulo': art,
          'destino': {'codigo': 'BCE-K-L01', 'nombre': 'Zona K, lote 1'}
        }),
        ('VA A', 'ZONA K · LOTE 01', ColorPlaca.amarilla));
    expect(placaDeEscaneo('entrada', {'resultado': 'sobra', 'articulo': art, 'destino': null, 'sinLugar': true}),
        ('', 'SIN LUGAR: SE QUEDA EN ZONA MUERTA', ColorPlaca.roja));
    expect(placaDeEscaneo('entrada', {'resultado': 'fuera', 'articulo': art}), isNull);
    expect(placaDeEscaneo('entrada', {'resultado': 'no_reconocido'}), isNull);
  });

  test('placa de salida: origen o sin ubicación', () {
    expect(
        placaDeEscaneo('salida', {
          'resultado': 'ok',
          'articulo': art,
          'origen': {'codigo': 'BCE-J-L03', 'nombre': 'Zona J, lote 3'}
        }),
        ('TÓMALA DE', 'ZONA J · LOTE 03', ColorPlaca.amarilla));
    expect(placaDeEscaneo('salida', {'resultado': 'ok', 'articulo': art, 'sinUbicacion': true}),
        ('', 'SIN UBICACIÓN REGISTRADA', ColorPlaca.gris));
  });

  test('tarjeta principal desde la respuesta real del servidor', () {
    final l = Lectura.deEscaneo('entrada', {
      'resultado': 'ok',
      'duplicado': false,
      'articulo': art,
      'linea': {'esperado': 2, 'hecho': 1, 'danadas': 0},
      'destino': {'codigo': 'BCE-K-L01', 'nombre': 'Zona K, lote 1', 'motivo': 'su rin'},
      'sinLugar': false,
      'mensaje': '1 de 2',
    });
    expect(l.tono, Tono.ok);
    expect(l.estado, 'Bien');
    expect(l.medida, '235/65R18');
    expect(l.cuenta, '1 de 2');
    expect(l.mensaje, isNull); // igual a la cuenta: no se repite
    expect(l.clave, 'MAU-959'); // habilita Dañada / Quitar
    expect(l.placa?.$2, 'ZONA K · LOTE 01');

    final e = Lectura.deEscaneo('salida', {'resultado': 'error', 'mensaje': 'Ya están las 8; regresa esta llanta', 'articulo': art});
    expect(e.tono, Tono.error);
    expect(e.mensaje, 'Ya están las 8; regresa esta llanta');
    expect(e.clave, isNull);
    expect(e.placa, isNull);
  });
}
