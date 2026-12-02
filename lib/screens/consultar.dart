import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'documentos.dart' show buscarUbicacion;

class ConsultarScreen extends StatefulWidget {
  /// false mientras la pestaña está oculta: no recibe escaneos.
  final bool activa;
  const ConsultarScreen({super.key, this.activa = true});
  @override
  State<ConsultarScreen> createState() => _ConsultarScreenState();
}

class _ConsultarScreenState extends State<ConsultarScreen> {
  final _ctrl = TextEditingController();
  List<Ubicacion> _ubics = [];
  bool _cargando = false;
  String? _error, _desconocido;
  List<Articulo>? _arts;
  Map? _ubicacion; // { codigo, nombre, contenido }
  List<Map>? _historial;

  @override
  void initState() {
    super.initState();
    Api.ubicaciones().then((l) => mounted ? setState(() => _ubics = l) : null).catchError((_) => null);
  }

  Future<void> _consultar(String q, {bool escaneo = false}) async {
    q = q.trim();
    if (q.isEmpty || _cargando) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _cargando = true;
      _error = _desconocido = null;
      _arts = null;
      _ubicacion = null;
      _historial = null;
    });
    try {
      final u = buscarUbicacion(q, _ubics);
      if (u != null) {
        _ubicacion = await Api.get('/ubicaciones/${Uri.encodeComponent(u.codigo)}') as Map;
        if (escaneo) sentir(Tono.ok);
      } else {
        _arts = await Api.buscar(q);
        if (_arts!.isEmpty) {
          if (escaneo) {
            _error = 'Código no reconocido: $q';
            _desconocido = q;
            sentir(Tono.error);
          } else {
            _error = 'Sin resultados para "$q". Prueba con la medida (205/55R16) o la clave.';
          }
        } else if (escaneo) {
          sentir(Tono.ok);
        }
      }
    } catch (e) {
      _error = explicar(e);
      sentir(Tono.error);
    }
    if (mounted) setState(() => _cargando = false);
    _cargarHistorial();
  }

  /// Últimos movimientos del lote o de la llanta mostrada (solo si es una).
  Future<void> _cargarHistorial() async {
    final suc = Api.usuario?.sucursal;
    final filtro = _ubicacion != null
        ? 'ubicacion=${Uri.encodeQueryComponent('${_ubicacion!['codigo']}')}'
        : _arts?.length == 1
            ? 'clave=${Uri.encodeQueryComponent(_arts!.first.clave)}'
            : null;
    if (suc == null || filtro == null) return;
    try {
      final h = (await Api.get('/historial/${Uri.encodeComponent(suc)}?$filtro&limite=10') as List).whereType<Map>().toList();
      if (mounted) setState(() => _historial = h);
    } catch (_) {
      // El historial es complementario: si falla, no se muestra.
    }
  }

  Future<void> _vincular() async {
    final a = await vincularCodigo(context, _desconocido!);
    if (a != null && mounted) {
      setState(() {
        _error = _desconocido = null;
        _arts = [a];
      });
      _cargarHistorial();
    }
  }

  @override
  Widget build(BuildContext context) => ScanScope(
        activo: widget.activa,
        onScan: (c) {
          _ctrl.text = c;
          _consultar(c, escaneo: true);
        },
        child: Scaffold(
          appBar: AppBar(title: const Text('Consultar'), actions: [
            const PendientesChip(),
            IconButton(
              icon: const Icon(Icons.photo_camera_rounded),
              tooltip: 'Escanear con cámara',
              onPressed: () async {
                final c = await leerConCamara(context);
                if (c != null) {
                  _ctrl.text = c;
                  _consultar(c, escaneo: true);
                }
              },
            ),
          ]),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            if (_arts == null && _ubicacion == null && _error == null && !_cargando)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
                decoration:
                    BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(radioTarjeta), boxShadow: sombra),
                child: Column(children: [
                  IconoCirculo(Icons.barcode_reader, fondo: azul.withValues(alpha: 0.1), color: azul, tam: 88),
                  const SizedBox(height: 6),
                  const SizedBox(height: 6),
                  Text('Escanea una llanta o una ubicación', textAlign: TextAlign.center, style: cond(30, height: 1.1)),
                  const Text('O escribe la medida o la clave abajo', style: TextStyle(fontSize: 16, color: gris)),
                ]),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _ctrl,
              style: const TextStyle(fontSize: 19),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Medida o clave (205/55R16)',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward_rounded), onPressed: () => _consultar(_ctrl.text)),
              ),
              onSubmitted: _consultar,
            ),
            if (_cargando) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
            if (_error != null)
              Container(
                margin: const EdgeInsets.only(top: 16),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                    color: _desconocido != null ? rojo : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _desconocido != null ? rojo : linea)),
                child: Text(_error!, style: cond(22, color: _desconocido != null ? Colors.white : tinta, height: 1.15)),
              ),
            if (_desconocido != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: OutlinedButton.icon(
                    onPressed: _vincular, icon: const Icon(Icons.link_rounded), label: const Text('Vincular a un artículo')),
              ),
            if (_ubicacion != null) _contenidoUbicacion(_ubicacion!),
            for (final a in _arts ?? <Articulo>[]) _articulo(a),
            if (_historial != null) _seccionHistorial(_historial!),
          ]),
        ),
      );

  Widget _seccionHistorial(List<Map> h) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(4, 20, 4, 6), child: Text('Últimos movimientos', style: cond(22))),
        if (h.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text('Sin movimientos registrados todavía.', style: TextStyle(fontSize: 16, color: gris)),
          )
        else
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(radioTarjeta), boxShadow: sombra),
            child: Column(children: [
              for (final (i, m) in h.indexed) ...[
                if (i > 0) const Divider(),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(_n(m['cantidad']) < 0 ? Icons.remove_circle_rounded : Icons.add_circle_rounded,
                        color: _n(m['cantidad']) < 0 ? gris : azul, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(textoHistorial(m), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                        Text(
                          [
                            if (_ubicacion != null && m['medida'] != null) '${m['medida']}',
                            if (m['folio'] != null) '${m['folio']}',
                            if (m['motivo'] != null) '${m['motivo']}',
                            if (m['usuario'] != null) '${m['usuario']}',
                            _cuando(m['creado']),
                          ].where((x) => x.isNotEmpty).join('  ·  '),
                          style: const TextStyle(fontSize: 14, color: gris),
                        ),
                      ]),
                    ),
                  ]),
                ),
              ],
            ]),
          ),
      ]);

  static int _n(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

  // shortcut: "creado" llega como hora local del servidor sin zona ("2026-11-27 10:33:39"); se lee como hora local del equipo.
  static String _cuando(dynamic creado) {
    final t = DateTime.tryParse('${creado ?? ''}'.replaceFirst(' ', 'T'));
    return t == null ? '' : tiempoRelativo(t);
  }

  Widget _contenidoUbicacion(Map u) {
    final cont = (u['contenido'] as List? ?? []).whereType<Map>().toList();
    final total = cont.fold<int>(0, (s, x) => s + ((x['cantidad'] as num?)?.toInt() ?? 0));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 16),
      Placa(rotulo: '${u['codigo']}', texto: textoPlaca('${u['nombre']}')),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
        child: Text('${miles(total)} piezas', style: cond(28)),
      ),
      if (cont.isEmpty)
        const Aviso(icono: Icons.inbox_rounded, titulo: 'Vacía', detalle: 'No hay llantas registradas en esta ubicación.'),
      for (final x in cont)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${x['medida'] ?? ''}', style: cond(24, height: 1.1)),
                  Text('${x['desc'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15)),
                  Text('${x['clave'] ?? ''}', style: const TextStyle(fontSize: 14, color: gris)),
                ]),
              ),
              Text('${x['cantidad']}', style: cond(36, color: azul)),
            ]),
          ),
        ),
    ]);
  }

  Widget _articulo(Articulo a) {
    Widget numero(String t, int n) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(miles(n), style: cond(36, color: azul, height: 1.05)),
            Text(t, style: const TextStyle(fontSize: 15, color: gris)),
          ]),
        );
    final red = a.red.entries.where((e) => (e.value as num? ?? 0) > 0).toList();
    return Card(
      margin: const EdgeInsets.only(top: 14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(a.medida, style: cond(34, height: 1.05)),
          Text(a.desc, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          Text([a.marca, a.clave, if (a.mspn.isNotEmpty) 'MSPN ${a.mspn}'].where((x) => x.isNotEmpty).join('  ·  '),
              style: const TextStyle(fontSize: 14, color: gris)),
          const SizedBox(height: 12),
          Row(children: [numero('Existencia', a.existencia), numero('Acomodadas', a.acomodadas)]),
          if (a.ubicaciones.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Dónde está', style: cond(20)),
            const SizedBox(height: 4),
            for (final u in a.ubicaciones)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Expanded(child: Align(alignment: Alignment.centerLeft, child: Placa(texto: textoPlaca('${u['nombre']}'), chica: true))),
                  Text('${u['cantidad']}', style: cond(28)),
                ]),
              ),
          ],
          if (red.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('En otras sucursales', style: cond(20)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in red)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(8), border: Border.all(color: linea)),
                  child: Text('${e.key}  ${e.value}', style: cond(18, weight: FontWeight.w700)),
                ),
            ]),
          ],
        ]),
      ),
    );
  }
}
