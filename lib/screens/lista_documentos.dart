import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'cotejo.dart';
import 'documentos.dart';

// Lista de Entrada / Salida igual que las pestañas "Movimientos" de la plataforma (Documentos.jsx).

const _dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const _meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

int diasDesde(String f) {
  final d = DateTime.tryParse(f);
  if (d == null) return 0;
  final h = DateTime.now();
  return (DateTime(h.year, h.month, h.day).difference(DateTime(d.year, d.month, d.day)).inHours / 24).round();
}

String textoDia(String f) {
  final d = DateTime.tryParse(f);
  if (d == null) return f;
  final largo = '${_dias[d.weekday - 1]} ${d.day} ${_meses[d.month - 1]}';
  final n = diasDesde(f);
  return n == 0 ? 'Hoy, $largo' : n == 1 ? 'Ayer, $largo' : largo[0].toUpperCase() + largo.substring(1);
}

class DocumentosScreen extends StatefulWidget {
  final String tipo; // entrada | salida
  /// true: pantalla Movimientos (control Entradas/Salidas arriba, abre el detalle). false: Cotejar (abre el cotejo).
  final bool movimientos;
  const DocumentosScreen({super.key, required this.tipo, this.movimientos = false});
  @override
  State<DocumentosScreen> createState() => _DocumentosScreenState();
}

class _DocumentosScreenState extends State<DocumentosScreen> {
  List<DocumentoResumen>? _docs;
  String? _error;
  String _filtro = 'todas', _q = '';

  late String _tipo = widget.tipo;
  bool get _entrada => _tipo == 'entrada';

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final l = (await Api.get('/documentos?tipo=$_tipo') as List).cast<Map>();
      if (mounted) {
        setState(() {
          _docs = l.map(DocumentoResumen.new).toList();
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

  Future<void> _abrir(DocumentoResumen d) async {
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) =>
                widget.movimientos ? DetalleScreen(folio: d.folio, tipo: _tipo) : CotejoScreen(folio: d.folio, tipo: _tipo)));
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final docs = _docs ?? [];
    final filtros = <(String, String, bool Function(DocumentoResumen))>[
      ('todas', 'Todas', (_) => true),
      // Sin filtros de tipo (Proveedor, Cross-dock, Traspasos): igual que la plataforma, solo la búsqueda
    ].indexed
        // un filtro que da lo mismo que "Todas" (o nada) no sirve
        .where((e) => e.$1 == 0 || (docs.any(e.$2.$3) && !docs.every(e.$2.$3)))
        .map((e) => e.$2)
        .toList();
    final (activo, _, f) = filtros.firstWhere((x) => x.$1 == _filtro, orElse: () => filtros.first);
    final q = _q.trim().toLowerCase();
    final lista = docs
        .where((d) =>
            f(d) && (q.isEmpty || [d.folio, d.lugar, d.factura, d.crossdock].any((x) => x != null && x.toLowerCase().contains(q))))
        .toList();
    final pendientes = lista.where((d) => d.pendiente).toList();
    final porDia = <String, List<DocumentoResumen>>{};
    for (final d in lista.where((d) => !d.pendiente)) {
      porDia.putIfAbsent(d.fecha, () => []).add(d);
    }
    final dias = porDia.keys.toList()..sort((a, b) => b.compareTo(a));

    return Scaffold(
      appBar: AppBar(
          title: Text(widget.movimientos ? 'Movimientos' : (_entrada ? 'Cotejar entradas' : 'Cotejar salidas')),
          actions: const [PendientesChip()]),
      body: _docs == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _cargar,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
                if (widget.movimientos) ...[
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'entrada', label: Text('Entradas'), icon: Icon(Icons.move_to_inbox_rounded)),
                      ButtonSegment(value: 'salida', label: Text('Salidas'), icon: Icon(Icons.outbox_rounded)),
                    ],
                    selected: {_tipo},
                    onSelectionChanged: (v) {
                      setState(() {
                        _tipo = v.first;
                        _docs = null;
                        _filtro = 'todas';
                      });
                      _cargar();
                    },
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  style: const TextStyle(fontSize: 18),
                  decoration: InputDecoration(
                    hintText: _entrada ? 'Folio, proveedor, factura' : 'Folio, destino',
                    prefixIcon: const Icon(Icons.search_rounded),
                  ),
                  onChanged: (v) => setState(() => _q = v),
                ),
                if (_error != null)
                  Aviso(
                      icono: Icons.cloud_off_rounded,
                      titulo: 'No pude traer los documentos',
                      detalle: _error!,
                      error: true,
                      boton: 'Reintentar',
                      onBoton: _cargar),
                if (pendientes.isNotEmpty) ...[
                  _titulo(_entrada ? 'Por recibir' : 'Por surtir', '${pendientes.length}'),
                  for (final d in pendientes) _tarjetaPendiente(d),
                ],
                for (final dia in dias) ...[
                  _titulo(textoDia(dia),
                      '${porDia[dia]!.length} ${porDia[dia]!.length == 1 ? 'documento' : 'documentos'}, ${miles(porDia[dia]!.fold<int>(0, (s, d) => s + d.piezas))} pzas'),
                  Grupo(sangria: 64, children: [for (final d in porDia[dia]!) _fila(d)]),
                ],
                if (lista.isEmpty && _error == null)
                  Aviso(
                    icono: Icons.inbox_rounded,
                    titulo: 'No hay ${_entrada ? 'entradas' : 'salidas'}',
                    detalle: q.isEmpty && _filtro == 'todas'
                        ? 'No hay documentos por ahora. Desliza hacia abajo para revisar de nuevo.'
                        : 'Nada coincide con ese filtro${q.isEmpty ? '' : ' ni con "$_q"'}. Prueba con Todas o borra la búsqueda.',
                  ),
              ]),
            ),
    );
  }

  Widget _titulo(String t, String detalle) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 8, children: [
          Text(t, style: cond(22)),
          Text(detalle, style: const TextStyle(fontSize: 15, color: gris)),
        ]),
      );

  Widget _icono(DocumentoResumen d, {bool grande = false}) {
    final (icono, fondo, color) = d.crossdock != null
        ? (Icons.turn_right_rounded, amarillo, tinta)
        : d.esTraspaso
            ? (Icons.local_shipping_rounded, azul.withValues(alpha: 0.1), azul)
            : (Icons.factory_rounded, azul, Colors.white);
    final s = grande ? 48.0 : 40.0;
    return Container(
      width: s,
      height: s,
      decoration: BoxDecoration(color: fondo, shape: BoxShape.circle),
      child: Icon(icono, color: color, size: grande ? 26 : 22),
    );
  }

  String _folioFactura(DocumentoResumen d) => d.factura == null ? d.folio : '${d.folio}, factura ${d.factura}';

  Widget _chipCrossdock(DocumentoResumen d) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: amarillo, borderRadius: BorderRadius.circular(6)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.turn_right_rounded, size: 15, color: tinta),
          const SizedBox(width: 3),
          Text('Pasa a ${d.crossdock}', style: cond(16, height: 1.2)),
        ]),
      );

  List<Widget> _chipsRines(DocumentoResumen d, int max) => [
        for (final (rin, n) in d.rines.take(max))
          Container(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(5)),
            foregroundDecoration: BoxDecoration(border: Border.all(color: tinta), borderRadius: BorderRadius.circular(5)),
            clipBehavior: Clip.antiAlias,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                color: tinta,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(rin, style: cond(16, color: Colors.white, height: 1.2)),
              ),
              Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(miles(n), style: cond(16, height: 1.2)),
              ),
            ]),
          ),
        if (d.rines.length > max)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text('+${d.rines.length - max} rines', style: const TextStyle(fontSize: 14, color: gris)),
          ),
      ];

  Widget _tarjetaPendiente(DocumentoResumen d) {
    final n = diasDesde(d.fecha);
    final verbo = d.facturado ? 'Facturado' : (_entrada ? 'Enviado' : 'Generado');
    final cuando = n <= 0 ? 'hoy' : n == 1 ? 'ayer' : 'hace $n días';
    final chips = [if (d.crossdock != null) _chipCrossdock(d), ..._chipsRines(d, 4)];
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _abrir(d),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _icono(d, grande: true),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.lugar,
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  Text(_folioFactura(d), style: const TextStyle(fontSize: 15, color: gris)),
                ]),
              ),
            ]),
            const SizedBox(height: 10),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: Text('$verbo $cuando',
                    style: TextStyle(
                        fontSize: 15, color: n > 3 ? rojo : gris, fontWeight: n > 3 ? FontWeight.w700 : FontWeight.w400)),
              ),
              if (d.partidas == 0)
                const Text('Aún sin partidas', style: TextStyle(fontSize: 16, color: gris, fontWeight: FontWeight.w600))
              else
                Text.rich(TextSpan(children: [
                  TextSpan(text: miles(d.piezas), style: cond(36, height: 1)),
                  const TextSpan(text: ' pzas', style: TextStyle(fontSize: 16, color: gris, fontWeight: FontWeight.w600)),
                ])),
            ]),
            if (chips.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: chips),
            ],
            if (d.hechas > 0) ...[
              const SizedBox(height: 10),
              Text('${miles(d.hechas)} de ${miles(d.piezas)}',
                  style: TextStyle(fontWeight: FontWeight.w700, color: colorAvance(d.hechas, d.piezas))),
              const SizedBox(height: 4),
              LinearProgressIndicator(
                value: d.piezas == 0 ? 0 : (d.hechas / d.piezas).clamp(0.0, 1.0),
                minHeight: 8,
                borderRadius: BorderRadius.circular(4),
                backgroundColor: Colors.white,
                color: colorAvance(d.hechas, d.piezas),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => _abrir(d),
              icon: Icon(widget.movimientos ? Icons.description_rounded : Icons.barcode_reader),
              label: Text(widget.movimientos ? 'Ver detalle' : (d.hechas > 0 ? 'Seguir' : (_entrada ? 'Recibir' : 'Surtir'))),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _fila(DocumentoResumen d) {
    final chips = [if (d.crossdock != null) _chipCrossdock(d), ..._chipsRines(d, 3)];
    final recibido = d.estado == 'Recibido';
    return InkWell(
      onTap: () => _abrir(d),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _icono(d),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.lugar, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              Text(_folioFactura(d), style: const TextStyle(fontSize: 14, color: gris)),
              if (chips.isNotEmpty) ...[
                const SizedBox(height: 4),
                Wrap(spacing: 5, runSpacing: 5, children: chips),
              ],
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(miles(d.piezas), style: cond(26, height: 1.1)),
            const SizedBox(height: 4),
            _badge(d.estado, recibido ? verde : gris),
            if (d.difs > 0)
              Text('${d.difs} con diferencia', style: const TextStyle(fontSize: 14, color: rojo, fontWeight: FontWeight.w700)),
            if (d.terminado) ...[const SizedBox(height: 3), _badge('Terminado', azul)],
          ]),
        ]),
      ),
    );
  }

  Widget _badge(String t, Color c) => t.isEmpty
      ? const SizedBox.shrink()
      : Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
          child: Text(t, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c)),
        );
}
