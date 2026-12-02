int _n(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
String _s(dynamic v) => v == null ? '' : '$v';

class Usuario {
  final String usuario, nombre, sucursal, sucursalNombre;
  Usuario(Map j)
      : usuario = _s(j['usuario']),
        nombre = _s(j['nombre']),
        sucursal = _s(j['sucursal']),
        sucursalNombre = _s(j['sucursalNombre']);
  Map<String, dynamic> toJson() =>
      {'usuario': usuario, 'nombre': nombre, 'sucursal': sucursal, 'sucursalNombre': sucursalNombre};
}

class DocumentoResumen {
  final String folio, tipo, lugar, estado, fecha;
  final String? factura, crossdock;
  final int piezas, hechas, partidas, difs;
  final bool pendiente, facturado, terminado;
  final List<(String, int)> rines;
  DocumentoResumen(Map j)
      : folio = _s(j['folio']),
        tipo = _s(j['tipo']),
        lugar = _s(j['lugar']),
        estado = _s(j['estado']),
        fecha = _s(j['fecha']),
        factura = j['factura'] == null || '${j['factura']}'.isEmpty ? null : '${j['factura']}',
        crossdock = j['crossdock'] == null || '${j['crossdock']}'.isEmpty ? null : '${j['crossdock']}',
        piezas = _n(j['piezas']),
        hechas = _n(j['hechas']),
        partidas = _n(j['partidas']),
        difs = _n(j['difs']),
        pendiente = j['pendiente'] == true,
        facturado = j['facturado'] == true,
        // terminado viene como fecha o null (antes bool); cualquier valor no nulo/false cuenta.
        terminado = j['terminado'] != null && j['terminado'] != false,
        rines = [
          for (final r in (j['rines'] as List? ?? []))
            if (r is List && r.length >= 2) (_s(r[0]), _n(r[1]))
        ];

  bool get esTraspaso => tipo.contains('raspaso');
  bool get esProveedor => tipo.contains('roveedor') && crossdock == null;
}

class Linea {
  final String clave, desc, mspn, medida, marca;
  final int esperado;
  int hecho;
  Linea(Map j)
      : clave = _s(j['clave']),
        desc = _s(j['desc']),
        mspn = _s(j['mspn']),
        medida = _s(j['medida']),
        marca = _s(j['marca']),
        esperado = _n(j['esperado']),
        hecho = _n(j['hecho']);
}

class Ubicacion {
  final String codigo, nombre, zona, tipo;
  Ubicacion(Map j)
      : codigo = _s(j['codigo']),
        nombre = _s(j['nombre']),
        zona = _s(j['zona']),
        tipo = _s(j['tipo']);
  Map<String, dynamic> toJson() => {'codigo': codigo, 'nombre': nombre, 'zona': zona, 'tipo': tipo};
}

class Articulo {
  final String clave, desc, mspn, medida, marca;
  final int existencia, acomodadas;
  final List<Map> ubicaciones; // { codigo, nombre, cantidad }
  final Map red; // { SUC: piezas }
  Articulo(Map j)
      : clave = _s(j['clave']),
        desc = _s(j['desc']),
        mspn = _s(j['mspn']),
        medida = _s(j['medida']),
        marca = _s(j['marca']),
        existencia = _n(j['existencia']),
        acomodadas = _n(j['acomodadas']),
        ubicaciones = (j['ubicaciones'] as List? ?? []).cast<Map>(),
        red = j['red'] as Map? ?? {};

  Map<String, dynamic> toLinea() => {'clave': clave, 'desc': desc, 'mspn': mspn, 'medida': medida, 'marca': marca};
}

String normCodigo(String s) => s.toUpperCase().replaceAll(RegExp(r'[\s\-]'), '');

/// Busca la línea del documento que corresponde a lo escaneado.
/// Orden: clave exacta, MSPN exacto, escaneo contiene MSPN (≥5), MSPN contiene escaneo (≥5).
Linea? matchLinea(String scan, List<Linea> lineas) {
  final n = normCodigo(scan);
  if (n.isEmpty) return null;
  bool Function(Linea) regla(bool Function(String m) f) => (l) {
        final m = normCodigo(l.mspn);
        return m.isNotEmpty && f(m);
      };
  final reglas = <bool Function(Linea)>[
    (l) => normCodigo(l.clave) == n,
    regla((m) => m == n),
    regla((m) => m.length >= 5 && n.contains(m)),
    // shortcut: pide ≥5 caracteres para que un escaneo corto ("16") no case con medio documento.
    regla((m) => n.length >= 5 && m.contains(n)),
  ];
  for (final r in reglas) {
    for (final l in lineas) {
      if (r(l)) return l;
    }
  }
  return null;
}

/// Miles con coma, como la plataforma (es-MX): 1547 -> "1,547".
String miles(int n) => n.abs() < 1000 ? '$n' : '${n < 0 ? '-' : ''}${n.abs().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')}';

// ---- Cotejo: cómo se ve cada respuesta de escaneo ----

/// Las tres respuestas de la Zebra: bien (verde), aviso (ámbar), error (rojo).
enum Tono { ok, aviso, error }

Tono tonoDeResultado(String? resultado) => switch (resultado) {
      'ok' => Tono.ok,
      'sobra' => Tono.aviso,
      _ => Tono.error, // fuera, error, no_reconocido o algo desconocido
    };

enum ColorPlaca { amarilla, roja, gris }

/// "Zona J, lote 3" → "ZONA J · LOTE 03" (como la señal en piso).
String textoPlaca(String nombre) => nombre
    .toUpperCase()
    .replaceAll(', ', ' · ')
    .replaceAllMapped(RegExp(r'\b(LOTE|RACK|NIVEL) (\d)\b'), (m) => '${m[1]} 0${m[2]}');

/// Placa que acompaña la respuesta de un escaneo: (rótulo, texto, color), o null si no aplica.
(String, String, ColorPlaca)? placaDeEscaneo(String tipo, Map r) {
  if (r['articulo'] == null || !(r['resultado'] == 'ok' || r['resultado'] == 'sobra')) return null;
  if (tipo == 'entrada') {
    final d = r['destino'];
    if (d is Map && d['nombre'] != null) return ('VA A', textoPlaca('${d['nombre']}'), ColorPlaca.amarilla);
    if (r['sinLugar'] == true) return ('', 'SIN LUGAR: SE QUEDA EN ZONA MUERTA', ColorPlaca.roja);
    return null;
  }
  final o = r['origen'];
  if (o is Map && o['nombre'] != null) return ('TÓMALA DE', textoPlaca('${o['nombre']}'), ColorPlaca.amarilla);
  if (r['sinUbicacion'] == true || o == null) return ('', 'SIN UBICACIÓN REGISTRADA', ColorPlaca.gris);
  return null;
}

// ---- Contar: lo contado vive en el equipo hasta enviarlo ----

class LineaConteo {
  final String clave, desc, medida, marca, mspn;
  int contado = 0;
  LineaConteo(Map a)
      : clave = _s(a['clave']),
        desc = _s(a['desc']),
        medida = _s(a['medida']),
        marca = _s(a['marca']),
        mspn = _s(a['mspn']);
}

/// Conteo ciego de un lote: suma por clave, en el orden en que aparecieron.
class Tally {
  final _lineas = <String, LineaConteo>{};
  List<LineaConteo> get lineas => _lineas.values.toList();
  int get total => _lineas.values.fold(0, (s, l) => s + l.contado);
  bool get vacio => _lineas.isEmpty;

  /// Suma [n] piezas del artículo (mapa con clave, desc, medida…). Regresa la línea.
  LineaConteo sumar(Map articulo, [int n = 1]) {
    final l = _lineas.putIfAbsent(_s(articulo['clave']), () => LineaConteo(articulo));
    l.contado += n;
    return l;
  }

  /// Quita 1; si llega a 0 la línea desaparece.
  void quitar(String clave) {
    final l = _lineas[clave];
    if (l == null) return;
    if (--l.contado <= 0) _lineas.remove(clave);
  }

  /// Línea ya contada que corresponde a lo escaneado (para contar sin señal lo que ya se vio).
  LineaConteo? buscar(String scan) {
    final m = matchLinea(scan, [for (final l in _lineas.values) Linea({'clave': l.clave, 'mspn': l.mspn})]);
    return m == null ? null : _lineas[m.clave];
  }

  List<Map<String, dynamic>> paraEnviar() => [
        for (final l in _lineas.values)
          if (l.contado > 0) {'clave': l.clave, 'contado': l.contado}
      ];
}

// ---- Embarcar ----

enum EstadoEmbarque { abajo, subiendo, arriba, sobra }

EstadoEmbarque estadoEmbarque(int surtido, int embarcado) => embarcado <= 0
    ? EstadoEmbarque.abajo
    : embarcado < surtido
        ? EstadoEmbarque.subiendo
        : embarcado == surtido
            ? EstadoEmbarque.arriba
            : EstadoEmbarque.sobra;

// ---- Historial ----

const _diasSemana = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const _mesesCortos = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

String horaMx(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${'${t.minute}'.padLeft(2, '0')} ${t.hour < 12 ? 'a. m.' : 'p. m.'}';
}

/// "hace un momento", "hace 5 min", "hoy 9:10 a. m.", "ayer 4:30 p. m.", "martes 4:30 p. m.", "25 nov 4:30 p. m.".
String tiempoRelativo(DateTime t, [DateTime? ahora]) {
  final a = ahora ?? DateTime.now();
  final min = a.difference(t).inMinutes;
  if (min < 1) return 'hace un momento';
  if (min < 60) return 'hace $min min';
  final dias = DateTime(a.year, a.month, a.day).difference(DateTime(t.year, t.month, t.day)).inHours ~/ 24;
  if (dias == 0) return 'hoy ${horaMx(t)}';
  if (dias == 1) return 'ayer ${horaMx(t)}';
  if (dias < 7) return '${_diasSemana[t.weekday - 1]} ${horaMx(t)}';
  return '${t.day} ${_mesesCortos[t.month - 1]} ${horaMx(t)}';
}

/// "Recibió · 4 · Zona muerta (recepción)" o con "origen → destino".
String textoHistorial(Map h) {
  final o = h['origenNombre'], d = h['destinoNombre'];
  final lugar = o != null && d != null ? '$o → $d' : '${o ?? d ?? ''}';
  return [_s(h['texto']), '${_n(h['cantidad']).abs()}', if (lugar.isNotEmpty) lugar].join(' · ');
}

/// "Levantado hoy 10:33 a. m. por Usuario de prueba" a partir de { creado, usuario }.
String textoLevantado(dynamic levantado, [DateTime? ahora]) {
  if (levantado is! Map) return '';
  final t = DateTime.tryParse(_s(levantado['creado']).replaceFirst(' ', 'T'));
  final por = _s(levantado['usuario']);
  return ['Levantado', if (t != null) tiempoRelativo(t, ahora), if (por.isNotEmpty) 'por $por'].join(' ');
}
