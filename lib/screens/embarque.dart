import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'cotejo.dart' show Lectura, TarjetaLectura, listaFaltan;
import 'documentos.dart' show buscarUbicacion;

const motivosEmbarque = ['Se va en otro viaje', 'No cupo en el camión', 'Dañada al cargar', 'Otro'];

int _n(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

Color colorEmbarque(EstadoEmbarque e) => switch (e) {
      EstadoEmbarque.abajo => gris,
      EstadoEmbarque.subiendo => azul,
      EstadoEmbarque.arriba => verde,
      EstadoEmbarque.sobra => ambar,
    };

/// Tarjeta principal a partir de la respuesta de POST /embarque/escaneo.
Lectura lecturaEmbarque(Map r) {
  final a = r['articulo'] as Map?;
  final l = r['linea'] as Map?;
  final ok = r['resultado'] == 'ok';
  final msg = r['mensaje'] == null ? null : '${r['mensaje']}';
  final cuenta = l == null ? null : '${_n(l['embarcado'])} de ${_n(l['surtido'])} arriba';
  return Lectura(
    tono: ok ? Tono.ok : Tono.error,
    estado: switch (r['resultado']) { 'ok' => 'Arriba', 'no_reconocido' => 'Código no reconocido', _ => 'No la subas' },
    medida: a?['medida'] == null ? null : '${a!['medida']}',
    detalle: a == null ? null : [a['desc'], a['marca']].where((x) => x != null && '$x'.isNotEmpty).join('  ·  '),
    cuenta: ok ? cuenta : null,
    mensaje: msg != null && cuenta != null && cuenta.startsWith(msg) ? null : msg, // no repetir "5 de 8"
    clave: ok && a != null ? '${a['clave']}' : null,
  );
}

class EmbarqueListaScreen extends StatefulWidget {
  const EmbarqueListaScreen({super.key});
  @override
  State<EmbarqueListaScreen> createState() => _EmbarqueListaScreenState();
}

class _EmbarqueListaScreenState extends State<EmbarqueListaScreen> {
  List<Map>? _docs;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final l = (await Api.get('/embarque') as List).whereType<Map>().toList();
      if (mounted) {
        setState(() {
          _docs = l;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _docs ??= [];
          _error = explicar(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final docs = _docs ?? [];
    final abiertos = docs.where((d) => d['embarcado'] == null).toList();
    final cerrados = docs.where((d) => d['embarcado'] != null).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Embarcar'), actions: const [PendientesChip()]),
      body: _docs == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _cargar,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
                if (_error != null)
                  Aviso(
                      icono: Icons.cloud_off_rounded,
                      titulo: 'No pude traer los embarques',
                      detalle: _error!,
                      error: true,
                      boton: 'Reintentar',
                      onBoton: _cargar),
                if (docs.isEmpty && _error == null)
                  const Aviso(
                      icono: Icons.local_shipping_rounded,
                      titulo: 'Nada por embarcar',
                      detalle: 'Aquí aparecen los traspasos cuando se termina su surtido. Desliza hacia abajo para revisar de nuevo.'),
                if (abiertos.isNotEmpty) ...[
                  Padding(padding: const EdgeInsets.fromLTRB(4, 4, 4, 6), child: Text('Por subir  ${abiertos.length}', style: cond(22))),
                  for (final d in abiertos) _tarjeta(d),
                ],
                if (cerrados.isNotEmpty) ...[
                  Padding(padding: const EdgeInsets.fromLTRB(4, 16, 4, 6), child: Text('Embarcados', style: cond(22))),
                  for (final d in cerrados) _tarjeta(d),
                ],
              ]),
            ),
    );
  }

  Widget _tarjeta(Map d) {
    final surtidas = _n(d['surtidas']), arriba = _n(d['embarcadas']);
    final c = colorEmbarque(estadoEmbarque(surtidas, arriba));
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => EmbarqueScreen(folio: '${d['folio']}')));
          _cargar();
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text('${d['folio']}', style: cond(24, height: 1.1))),
              if (d['embarcado'] != null)
                _badge('Embarcado', verde)
              else if (d['surtidoTerminado'] == false)
                _badge('Surtido sin terminar', gris),
            ]),
            Text('${d['lugar'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17)),
            const SizedBox(height: 8),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('$arriba', style: cond(34, color: c, height: 1)),
              Text(' / $surtidas arriba', style: cond(20, color: gris, weight: FontWeight.w700)),
            ]),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: surtidas == 0 ? 0 : (arriba / surtidas).clamp(0.0, 1.0),
              minHeight: 10,
              borderRadius: BorderRadius.circular(5),
              backgroundColor: panel,
              color: c,
            ),
          ]),
        ),
      ),
    );
  }
}

Widget _badge(String t, Color c) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
      child: Text(t, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c)),
    );

class EmbarqueScreen extends StatefulWidget {
  final String folio;
  const EmbarqueScreen({super.key, required this.folio});
  @override
  State<EmbarqueScreen> createState() => _EmbarqueScreenState();
}

class _EmbarqueScreenState extends State<EmbarqueScreen> {
  Map? _doc;
  String? _error;
  List<Ubicacion> _ubics = [];
  Lectura _hero = Lectura.vacio;
  final _scroll = ScrollController();
  final _fila = <String>[];
  bool _procesando = false, _cerrando = false;

  String get _ruta => '/embarque/${Uri.encodeComponent(widget.folio)}';
  List<Map> get _lineas => (_doc?['lineas'] as List? ?? []).whereType<Map>().toList();
  bool get _cerrado => _doc?['embarcado'] != null;

  @override
  void initState() {
    super.initState();
    _cargar();
    Api.ubicaciones().then((l) => mounted ? setState(() => _ubics = l) : null).catchError((_) => null);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final d = await Api.get(_ruta) as Map;
      if (mounted) {
        setState(() {
          _doc = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = explicar(e));
    }
  }

  void _mostrar(Lectura h) {
    setState(() => _hero = h);
    if (h.tono != null) destello(h.tono!);
    if (_scroll.hasClients) _scroll.animateTo(0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
  }

  void _onScan(String code) {
    if (_doc == null || _cerrando) return;
    if (_cerrado) {
      _mostrar(const Lectura(tono: Tono.error, estado: 'Embarque cerrado', mensaje: 'Ya no se puede escanear en este traspaso.'));
      return;
    }
    _fila.add(code);
    _procesar();
  }

  Future<void> _procesar() async {
    if (_procesando) return;
    _procesando = true;
    try {
      while (_fila.isNotEmpty && mounted) {
        final code = _fila.removeAt(0);
        if (buscarUbicacion(code, _ubics) != null) {
          _mostrar(const Lectura(tono: Tono.aviso, estado: 'Eso es una ubicación', mensaje: 'Aquí escanea cada llanta al subirla al camión.'));
          continue;
        }
        await _escanear(code);
      }
    } finally {
      _procesando = false;
    }
  }

  Future<void> _escanear(String codigo) async {
    Map? r;
    try {
      r = await Api.enviar('/embarque/escaneo', {'folio': widget.folio, 'codigo': codigo});
    } catch (e) {
      if (mounted) _mostrar(Lectura(tono: Tono.error, estado: 'No se registró', medida: codigo, mensaje: explicar(e)));
      return;
    }
    if (!mounted) return;
    if (r == null) {
      _mostrar(Lectura(tono: Tono.aviso, estado: 'Sin señal', medida: codigo, mensaje: 'Guardado, se enviará solo.'));
      return;
    }
    _mostrar(lecturaEmbarque(r));
    _cargar();
    if (r['resultado'] == 'no_reconocido') {
      final a = await noReconocido(context, codigo);
      if (a != null && mounted) await _escanear(codigo);
    }
  }

  Future<void> _bajar(String clave, String? medida) async {
    try {
      final r = await Api.enviar('/embarque/quitar', {'folio': widget.folio, 'clave': clave});
      if (!mounted) return;
      _mostrar(Lectura(tono: Tono.aviso, estado: r == null ? 'Sin señal: se bajará al volver' : 'Se bajó 1', medida: medida));
      _cargar();
    } catch (e) {
      if (mounted) _mostrar(Lectura(tono: Tono.error, estado: 'No se bajó', medida: medida, mensaje: explicar(e)));
    }
  }

  Future<void> _cerrar({String? motivo}) async {
    if (motivo == null) {
      final si = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('¿Cerrar embarque?', style: cond(28)),
          content: Text('Después ya no se puede escanear en ${widget.folio}.', style: const TextStyle(fontSize: 17)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Seguir subiendo')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Cerrar')),
          ],
        ),
      );
      if (si != true || !mounted) return;
    }
    setState(() => _cerrando = true);
    try {
      await Api.enviarCola();
      if (Api.pendientes.value > 0) {
        throw ApiError(0, 'Hay ${Api.pendientes.value} escaneos sin enviar. Busca señal y vuelve a intentar.');
      }
      final r = await Api.post('$_ruta/cerrar', {'motivo': ?motivo}) as Map;
      if (!mounted) return;
      final faltan = r['faltan'] is List ? r['faltan'] as List : const [];
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: Icon(faltan.isEmpty ? Icons.check_circle_rounded : Icons.warning_rounded, size: 56, color: faltan.isEmpty ? verde : ambar),
          title: Text(faltan.isEmpty ? 'Embarque cerrado completo' : 'Embarque cerrado con faltantes', style: cond(28)),
          content: faltan.isEmpty ? null : SingleChildScrollView(child: listaFaltan(faltan)),
          actions: [ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Listo'))],
        ),
      );
      if (mounted) Navigator.pop(context);
    } on ApiError catch (e) {
      final faltan = e.data is Map ? (e.data as Map)['faltan'] : null;
      if (e.status == 400 && faltan != null && motivo == null && mounted) {
        setState(() => _cerrando = false);
        final m = await elegirMotivo(context, '¿Por qué quedan abajo?', motivosEmbarque, encabezado: listaFaltan(faltan));
        if (m != null && mounted) await _cerrar(motivo: m);
        return;
      }
      if (mounted) _mostrar(Lectura(tono: Tono.error, estado: 'No se cerró', mensaje: e.mensaje));
    } catch (e) {
      if (mounted) _mostrar(Lectura(tono: Tono.error, estado: 'No se cerró', mensaje: explicar(e)));
    } finally {
      if (mounted) setState(() => _cerrando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _doc;
    return ScanScope(
      onScan: _onScan,
      child: Scaffold(
        appBar: AppBar(
            title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.folio, style: cond(24, color: Colors.white, height: 1.1)),
              const Text('Embarcar', style: TextStyle(fontSize: 14, color: Colors.white70)),
            ]),
            bottom: d == null ? null : progresoEnBarra(_n(d['embarcadas']), _n(d['surtidas']), 'arriba', detalle: '${d['lugar'] ?? ''}'),
            actions: [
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
                        titulo: 'No pude abrir ${widget.folio}',
                        detalle: _error!,
                        error: true,
                        boton: 'Reintentar',
                        onBoton: _cargar))
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _cargar,
                    child: ListView(controller: _scroll, padding: const EdgeInsets.fromLTRB(16, 12, 16, 16), children: [
                      TarjetaLectura(
                        lectura: _hero,
                        tituloVacio: _cerrado ? 'Embarque cerrado' : 'Escanea al subir',
                        detalleVacio: _cerrado ? 'Ya no se puede escanear en este traspaso.' : 'Cada llanta que sube al camión',
                        acciones: _hero.clave == null || _cerrado
                            ? const []
                            : [('Bajar 1', Icons.undo_rounded, () => _bajar(_hero.clave!, _hero.medida))],
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 20, 4, 6),
                        child: Text('Partidas  ${_lineas.length}', style: cond(22)),
                      ),
                      for (final l in _lineas) _linea(l),
                    ]),
                  ),
                ),
              ]),
        bottomNavigationBar: d == null
            ? null
            : BarraInferior(child: ElevatedButton.icon(
                    onPressed: _cerrando || _cerrado ? null : () => _cerrar(),
                    icon: _cerrando
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 3))
                        : const Icon(Icons.local_shipping_rounded),
                    label: Text(_cerrado ? 'Embarque cerrado' : 'Cerrar embarque'),
                  )),
      ),
    );
  }

  Widget _linea(Map l) {
    final surtido = _n(l['surtido']), embarcado = _n(l['embarcado']);
    final medida = '${l['medida'] ?? ''}';
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _cerrado
            ? null
            : () async {
                final bajar = await showModalBottomSheet<bool>(
                  context: context,
                  useSafeArea: true,
                  isScrollControlled: true,
                  builder: (ctx) => SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text(medida, style: cond(34, height: 1.1)),
                      Text('${l['desc'] ?? ''}', style: const TextStyle(fontSize: 16)),
                      Text('$embarcado de $surtido arriba', style: const TextStyle(fontSize: 16, color: gris)),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: embarcado > 0 ? () => Navigator.pop(ctx, true) : null,
                        icon: const Icon(Icons.undo_rounded),
                        label: const Text('Bajar 1'),
                      ),
                    ]),
                  ),
                );
                if (bajar == true && mounted) await _bajar('${l['clave']}', medida);
              },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(medida, style: cond(26, height: 1.1)),
                Text('${l['desc'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15)),
                Text('${l['clave'] ?? ''}', style: const TextStyle(fontSize: 14, color: gris)),
              ]),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(color: colorEmbarque(estadoEmbarque(surtido, embarcado)), borderRadius: BorderRadius.circular(10)),
              child: Text('$embarcado / $surtido', style: cond(26, color: Colors.white)),
            ),
          ]),
        ),
      ),
    );
  }
}
