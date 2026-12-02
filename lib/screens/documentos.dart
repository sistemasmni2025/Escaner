import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'cotejo.dart';

/// Color de avance hecho/esperado: gris sin empezar, azul en proceso, verde completo, ámbar de más.
Color colorAvance(int hecho, int esperado) => hecho == 0
    ? gris
    : hecho < esperado
        ? azul
        : hecho == esperado
            ? verde
            : ambar;

Ubicacion? buscarUbicacion(String code, List<Ubicacion> ubics) {
  final n = normCodigo(code);
  for (final u in ubics) {
    if (normCodigo(u.codigo) == n) return u;
  }
  return null;
}

/// Detalle de solo lectura de un documento (Movimientos). El botón "Cotejar" abre el cotejo.
class DetalleScreen extends StatefulWidget {
  final String folio, tipo; // tipo: entrada | salida
  const DetalleScreen({super.key, required this.folio, required this.tipo});
  @override
  State<DetalleScreen> createState() => _DetalleScreenState();
}

class _DetalleScreenState extends State<DetalleScreen> {
  Map? _doc;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final d = await Api.get('/documentos/${Uri.encodeComponent(widget.folio)}') as Map;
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

  @override
  Widget build(BuildContext context) {
    final d = _doc;
    final lineas = (d?['lineas'] as List? ?? []).cast<Map>().map(Linea.new).toList();
    final esperado = lineas.fold<int>(0, (s, l) => s + l.esperado), hecho = lineas.fold<int>(0, (s, l) => s + l.hecho);
    final terminado = d != null && d['terminado'] != null && d['terminado'] != false;
    return Scaffold(
      appBar: AppBar(title: Text(widget.folio), actions: const [PendientesChip()]),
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
          : RefreshIndicator(
              onRefresh: _cargar,
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration:
                      BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(radioTarjeta), boxShadow: sombra),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${d['tipo'] ?? ''}', style: const TextStyle(fontSize: 15, color: gris)),
                    Text('${d['lugar'] ?? ''}', style: cond(26, height: 1.15)),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      _estado('${d['estado'] ?? ''}'),
                      if (terminado) _estado('Terminado en piso', color: azul),
                      Text('${d['fecha'] ?? ''}', style: const TextStyle(fontSize: 15, color: gris)),
                    ]),
                    const SizedBox(height: 12),
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text('$hecho', style: cond(36, color: colorAvance(hecho, esperado), height: 1)),
                      Text(' / $esperado piezas', style: cond(22, color: gris, weight: FontWeight.w700)),
                    ]),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: esperado == 0 ? 0 : (hecho / esperado).clamp(0.0, 1.0),
                      minHeight: 12,
                      borderRadius: BorderRadius.circular(6),
                      backgroundColor: panel,
                      color: colorAvance(hecho, esperado),
                    ),
                  ]),
                ),
                Padding(padding: const EdgeInsets.fromLTRB(4, 20, 4, 6), child: Text('Partidas  ${lineas.length}', style: cond(22))),
                if (lineas.isEmpty)
                  const Aviso(
                      icono: Icons.inventory_2_rounded,
                      titulo: 'Aún sin partidas',
                      detalle: 'Todavía no aparece lo que viene en este documento. Vuelve a revisar en un rato.'),
                for (final l in lineas)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(l.medida, style: cond(24, height: 1.1)),
                            Text(l.desc, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15)),
                            Text([l.marca, l.clave].where((x) => x.isNotEmpty).join('  ·  '),
                                style: const TextStyle(fontSize: 14, color: gris)),
                          ]),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                          decoration: BoxDecoration(color: colorAvance(l.hecho, l.esperado), borderRadius: BorderRadius.circular(10)),
                          child: Text('${l.hecho} / ${l.esperado}', style: cond(24, color: Colors.white)),
                        ),
                      ]),
                    ),
                  ),
              ]),
            ),
      bottomNavigationBar: d == null
          ? null
          : BarraInferior(child: ElevatedButton.icon(
                  icon: const Icon(Icons.barcode_reader),
                  label: const Text('Cotejar'),
                  onPressed: () async {
                    await Navigator.push(
                        context, MaterialPageRoute(builder: (_) => CotejoScreen(tipo: widget.tipo, folio: widget.folio)));
                    _cargar();
                  },
                )),
    );
  }

  Widget _estado(String t, {Color? color}) {
    if (t.isEmpty) return const SizedBox.shrink();
    final c = color ?? (t.startsWith('Recibido') ? verde : gris);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
      child: Text(t, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c)),
    );
  }
}
