import 'package:escaner/models.dart';
import 'package:escaner/screens/cotejo.dart' show faltanDe;
import 'package:escaner/screens/embarque.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const a = {'clave': 'MAU-959', 'desc': 'PRIMACY 5', 'medida': '235/65R18', 'marca': 'Michelin', 'mspn': '17599'};
  const b = {'clave': 'OAC-627', 'desc': 'RM185', 'medida': '11R22.5', 'marca': 'Roadmaster', 'mspn': '124086'};

  group('conteo (tally)', () {
    test('suma por clave en orden de aparición', () {
      final t = Tally()
        ..sumar(a)
        ..sumar(b)
        ..sumar(a)
        ..sumar({'clave': 'OAC-627'}, 5); // "+ varias" solo con la clave
      expect(t.lineas.map((l) => l.clave), ['MAU-959', 'OAC-627']);
      expect(t.lineas.map((l) => l.contado), [2, 6]);
      expect(t.lineas.last.medida, '11R22.5'); // conserva los datos del primer escaneo
      expect(t.total, 8);
      expect(t.paraEnviar(), [
        {'clave': 'MAU-959', 'contado': 2},
        {'clave': 'OAC-627', 'contado': 6},
      ]);
    });

    test('−1 hasta cero quita la línea', () {
      final t = Tally()..sumar(a);
      t.quitar('MAU-959');
      expect(t.vacio, isTrue);
      expect(t.paraEnviar(), isEmpty); // lote vacío también es conteo válido
      t.quitar('NO-EXISTE'); // no truena
    });

    test('reconoce sin señal lo ya contado por clave o MSPN', () {
      final t = Tally()..sumar(a);
      expect(t.buscar('17599')?.clave, 'MAU-959');
      expect(t.buscar('mau-959')?.clave, 'MAU-959');
      expect(t.buscar('124086'), isNull);
    });
  });

  group('embarque', () {
    test('estado de la línea', () {
      expect(estadoEmbarque(8, 0), EstadoEmbarque.abajo);
      expect(estadoEmbarque(8, 5), EstadoEmbarque.subiendo);
      expect(estadoEmbarque(8, 8), EstadoEmbarque.arriba);
      expect(estadoEmbarque(8, 9), EstadoEmbarque.sobra);
      expect(estadoEmbarque(0, 0), EstadoEmbarque.abajo);
    });

    test('tarjeta principal', () {
      final ok = lecturaEmbarque({
        'resultado': 'ok',
        'mensaje': '5 de 8',
        'articulo': a,
        'linea': {'surtido': 8, 'embarcado': 5}
      });
      expect(ok.tono, Tono.ok);
      expect(ok.cuenta, '5 de 8 arriba');
      expect(ok.clave, 'MAU-959'); // habilita "Bajar 1"
      final err = lecturaEmbarque({'resultado': 'error', 'mensaje': 'Esta sobra: ya subieron las 8', 'articulo': a});
      expect(err.tono, Tono.error);
      expect(err.estado, 'No la subas');
      expect(err.mensaje, 'Esta sobra: ya subieron las 8');
      expect(err.clave, isNull);
      expect(lecturaEmbarque({'resultado': 'no_reconocido', 'mensaje': 'x'}).estado, 'Código no reconocido');
    });

    test('faltantes de embarque y de cotejo', () {
      expect(faltanDe({'surtido': 8, 'embarcado': 5}), 3);
      expect(faltanDe({'esperado': 12, 'hecho': 10}), 2);
    });
  });

  group('historial', () {
    final ahora = DateTime(2026, 11, 27, 16, 0);
    test('tiempo relativo', () {
      expect(tiempoRelativo(ahora.subtract(const Duration(seconds: 20)), ahora), 'hace un momento');
      expect(tiempoRelativo(ahora.subtract(const Duration(minutes: 5)), ahora), 'hace 5 min');
      expect(tiempoRelativo(DateTime(2026, 11, 27, 9, 10), ahora), 'hoy 9:10 a. m.');
      expect(tiempoRelativo(DateTime(2026, 11, 26, 16, 30), ahora), 'ayer 4:30 p. m.');
      expect(tiempoRelativo(DateTime(2026, 11, 24, 12, 5), ahora), 'martes 12:05 p. m.');
      expect(tiempoRelativo(DateTime(2026, 11, 2, 0, 15), ahora), '2 nov 12:15 a. m.');
    });

    test('quién y cuándo se levantó un lote', () {
      expect(textoLevantado({'creado': '2026-11-27 10:33:39', 'usuario': 'Usuario de prueba'}, ahora),
          'Levantado hoy 10:33 a. m. por Usuario de prueba');
      expect(textoLevantado(null), '');
      expect(textoLevantado({'usuario': 'Ana'}), 'Levantado por Ana');
    });

    test('texto del movimiento', () {
      expect(textoHistorial({'texto': 'Recibió', 'cantidad': 4, 'origenNombre': null, 'destinoNombre': 'Zona muerta'}),
          'Recibió · 4 · Zona muerta');
      expect(textoHistorial({'texto': 'Acomodó', 'cantidad': 12, 'origenNombre': 'Zona muerta', 'destinoNombre': 'Zona J, lote 3'}),
          'Acomodó · 12 · Zona muerta → Zona J, lote 3');
      expect(textoHistorial({'texto': 'Quitó (recibió)', 'cantidad': -1}), 'Quitó (recibió) · 1');
    });
  });
}
