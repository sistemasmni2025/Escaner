import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'documentos.dart' show buscarUbicacion;

int _n(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

/// Acomodo por tandas: de zona muerta a su lote.
class AcomodoScreen extends StatefulWidget {
  const AcomodoScreen({super.key});
  @override
  State<AcomodoScreen> createState() => _AcomodoScreenState();
}

class _AcomodoScreenState extends State<AcomodoScreen> {
  Map? _data;
  String? _error, _resaltado, _mensaje;
  Tono _tono = Tono.ok;
  List<Ubicacion> _ubics = [];
  bool _ocupado = false;

  List<Map> get _tareas => (_data?['tareas'] as List? ?? []).whereType<Map>().toList();
  List<Map> get _sinLugar => (_data?['sinLugar'] as List? ?? []).whereType<Map>().toList();

  @override
  void initState() {
    super.initState();
    _cargar();
    Api.ubicaciones().then((l) => mounted ? setState(() => _ubics = l) : null).catchError((_) => null);
  }

  Future<void> _cargar() async {
    try {
      final d = await Api.get('/acomodo') as Map;
      if (mounted) {
        setState(() {
          _data = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = explicar(e));
    }
  }

  void _decir(Tono t, String m, {String? resaltar}) {
    destello(t);
    setState(() {
      _tono = t;
      _mensaje = m;
      _resaltado = resaltar;
    });
  }

  Future<void> _onScan(String code) async {
    if (_data == null || _ocupado) return;
    setState(() => _ocupado = true);
    try {
      final u = buscarUbicacion(code, _ubics);
      if (u != null) {
        await _lote(u);
      } else {
        await _llanta(code);
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _lote(Ubicacion u) async {
    final zm = _data?['zonaMuerta'];
    if (zm is Map && normCodigo('${zm['codigo']}') == normCodigo(u.codigo)) {
      _decir(Tono.aviso, 'Esa es la zona muerta. Escanea el lote a donde llevas las llantas.');
      return;
    }
    final tareas = _tareas.where((t) => normCodigo('${t['destino']}') == normCodigo(u.codigo)).toList();
    if (tareas.isEmpty) {
      // Otro lote: el operador elige qué lleva y el servidor valida si cabe.
      final t = await _elegirDeZonaMuerta(u);
      if (t == null || !mounted) return;
      final n = await pedirCantidad(context,
          titulo: 'Lleva a ${textoPlaca(u.nombre)}',
          detalle: '${t['medida'] ?? ''}  ·  ${t['desc'] ?? ''}',
          inicial: _n(t['cantidad']),
          maximo: _n(t['cantidad']),
          accion: 'Acomodar');
      if (n != null && mounted) await _acomodar(t, n, u);
      return;
    }
    for (final t in tareas) {
      if (!mounted) return;
      final n = await pedirCantidad(context,
          titulo: 'Lleva a ${textoPlaca(u.nombre)}',
          detalle: '${t['medida'] ?? ''}  ·  ${t['marca'] ?? ''}  ·  ${t['desc'] ?? ''}',
          inicial: _n(t['cantidad']),
          maximo: _n(t['cantidad']),
          accion: 'Acomodar');
      if (n != null && mounted) await _acomodar(t, n, u);
    }
  }

  Future<Map?> _elegirDeZonaMuerta(Ubicacion u) {
    final porClave = <String, Map>{};
    for (final t in [..._tareas, ..._sinLugar]) {
      final c = '${t['clave']}';
      final prev = porClave[c];
      porClave[c] = prev == null ? {...t} : {...prev, 'cantidad': _n(prev['cantidad']) + _n(t['cantidad'])};
    }
    return hojaBuscador<Map>(
      context,
      titulo: '¿Qué llevas a ${textoPlaca(u.nombre)}?',
      subtitulo: 'Este lote no tiene tareas. Elige la llanta de zona muerta; el sistema revisa si cabe.',
      pista: 'Medida o clave',
      buscar: (q) async {
        final n = q.toUpperCase();
        return porClave.values
            .where((t) => n.isEmpty || '${t['medida']} ${t['clave']} ${t['desc']}'.toUpperCase().contains(n))
            .toList();
      },
      item: (t) => ('${_n(t['cantidad'])} × ${t['medida'] ?? ''}', '${t['marca'] ?? ''}  ·  ${t['desc'] ?? ''}'),
    );
  }

  Future<void> _acomodar(Map t, int n, Ubicacion u) async {
    try {
      final r = await Api.enviar('/acomodo', {'clave': '${t['clave']}', 'cantidad': n, 'destino': u.codigo});
      if (!mounted) return;
      if (r == null) {
        _decir(Tono.aviso, 'Sin señal: guardado, se enviará solo.');
      } else {
        _decir(Tono.ok, '${r['mensaje'] ?? 'Listo: $n a ${u.nombre}'}');
      }
      _cargar();
    } catch (e) {
      if (mounted) _decir(Tono.error, explicar(e));
    }
  }

  Future<void> _llanta(String code) async {
    Articulo? a;
    try {
      a = await Api.articuloPorCodigo(code);
    } catch (e) {
      if (mounted) _decir(Tono.error, explicar(e));
      return;
    }
    if (!mounted) return;
    if (a == null) {
      _decir(Tono.error, 'Código no reconocido: $code');
      return;
    }
    final clave = a.clave;
    final t = _tareas.where((t) => '${t['clave']}' == clave).firstOrNull;
    if (t != null) {
      _decir(Tono.ok, 'Esta llanta va a ${textoPlaca('${t['nombre']}')}', resaltar: '${t['destino']}');
    } else if (_sinLugar.any((t) => '${t['clave']}' == clave)) {
      _decir(Tono.error, 'Esta llanta no tiene lugar: se queda en zona muerta. Avisa a tu jefe.');
    } else {
      _decir(Tono.error, '${a.medida} no está en zona muerta.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final grupos = <String, List<Map>>{};
    for (final t in _tareas) {
      grupos.putIfAbsent('${t['destino']}', () => []).add(t);
    }
    // El lote señalado por la última llanta escaneada va primero.
    final orden = grupos.keys.toList()..sort((a, b) => (b == _resaltado ? 1 : 0) - (a == _resaltado ? 1 : 0));
    return ScanScope(
      onScan: _onScan,
      child: Scaffold(
        appBar: AppBar(title: const Text('Acomodar'), actions: [
          const PendientesChip(),
          IconButton(
            icon: const Icon(Icons.photo_camera_rounded),
            tooltip: 'Escanear con cámara',
            onPressed: () async {
              final c = await leerConCamara(context);
              if (c != null) _onScan(c);
            },
          ),
        ]),
        body: d == null
            ? Center(
                child: _error == null
                    ? const CircularProgressIndicator()
                    : Aviso(
                        icono: Icons.cloud_off_rounded,
                        titulo: 'No pude traer las tareas',
                        detalle: _error!,
                        error: true,
                        boton: 'Reintentar',
                        onBoton: _cargar))
            : RefreshIndicator(
                onRefresh: _cargar,
                child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration:
                        BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(radioTarjeta), boxShadow: sombra),
                    child: Row(children: [
                      const IconoCirculo(Icons.shelves, tam: 56),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Zona muerta', style: cond(18, color: gris, weight: FontWeight.w700, height: 1.1)),
                          Text('${miles(_n(d['enZonaMuerta']))} piezas', style: cond(36, height: 1.05)),
                          const Text('Escanea la etiqueta del lote a donde las llevas.', style: TextStyle(fontSize: 15, color: gris)),
                        ]),
                      ),
                    ]),
                  ),
                  if (_ocupado) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator()),
                  if (_mensaje != null)
                    Container(
                      margin: const EdgeInsets.only(top: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: colorTono(_tono), borderRadius: BorderRadius.circular(radioTarjeta)),
                      child: Text(_mensaje!, style: cond(24, color: _tono == Tono.aviso ? tinta : Colors.white, height: 1.15)),
                    ),
                  if (_error != null)
                    Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: rojo, fontSize: 16))),
                  if (grupos.isEmpty && _sinLugar.isEmpty)
                    const Aviso(
                        icono: Icons.done_all_rounded,
                        titulo: 'Zona muerta vacía',
                        detalle: 'No hay llantas por acomodar. Lo que recibas en Entradas aparecerá aquí.'),
                  if (grupos.isNotEmpty)
                    Padding(padding: const EdgeInsets.fromLTRB(4, 20, 4, 6), child: Text('Por acomodar', style: cond(22))),
                  for (final k in orden) _grupo(grupos[k]!, k == _resaltado),
                  if (_sinLugar.isNotEmpty) ..._seccionSinLugar(),
                ]),
              ),
      ),
    );
  }

  Widget _grupo(List<Map> ts, bool resaltado) => Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: resaltado ? azul : linea, width: resaltado ? 4 : 1),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Placa(rotulo: 'LLEVA A', texto: textoPlaca('${ts.first['nombre'] ?? ts.first['destino']}')),
          const SizedBox(height: 10),
          for (final t in ts)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${_n(t['cantidad'])} ×', style: cond(28, color: azul, height: 1.1)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${t['medida'] ?? ''}  ${t['marca'] ?? ''}', style: cond(22, height: 1.15)),
                    Text('${t['desc'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15)),
                    if ('${t['motivo'] ?? ''}'.isNotEmpty)
                      Text('Por ${t['motivo']}', style: const TextStyle(fontSize: 14, color: gris)),
                  ]),
                ),
              ]),
            ),
        ]),
      );

  List<Widget> _seccionSinLugar() => [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 20, 4, 2),
          child: Row(children: [
            const Icon(Icons.error_rounded, color: rojo),
            const SizedBox(width: 6),
            Text('Sin lugar', style: cond(22, color: rojo)),
          ]),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 0, 4, 6),
          child: Text('No caben en ninguna zona. Se quedan en zona muerta; avisa a tu jefe.', style: TextStyle(fontSize: 15, color: gris)),
        ),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: rojo, width: 2)),
          child: Column(children: [
            for (final t in _sinLugar)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Text('${_n(t['cantidad'])} ×', style: cond(26, color: rojo)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('${t['medida'] ?? ''}  ${t['desc'] ?? ''}',
                        maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16)),
                  ),
                ]),
              ),
          ]),
        ),
      ];
}
