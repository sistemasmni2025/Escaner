import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'acomodo.dart';
import 'conteo.dart';
import 'embarque.dart';
import 'lista_documentos.dart';

class InicioScreen extends StatefulWidget {
  const InicioScreen({super.key});
  @override
  State<InicioScreen> createState() => _InicioScreenState();
}

class _InicioScreenState extends State<InicioScreen> {
  int? _entradas, _salidas, _zonaMuerta, _embarcar;
  String? _avanceLev; // "45 de 196 lotes"
  bool _levCerrado = false; // levantamiento cerrado por el jefe: ya no se muestra

  @override
  void initState() {
    super.initState();
    _contar();
  }

  /// Números de las tarjetas. Si algo falla, esa tarjeta muestra un guion.
  Future<void> _contar() async {
    Future<int?> pendientes(String t) async {
      try {
        return ((await Api.get('/documentos?tipo=$t')) as List).whereType<Map>().where((d) => d['pendiente'] == true).length;
      } catch (_) {
        return null;
      }
    }

    final suc = Api.usuario?.sucursal;
    if (suc != null) {
      Api.get('/levantamiento/${Uri.encodeComponent(suc)}?resumen=1').then((l) {
        if (mounted && l is Map && l['total'] != null) {
          setState(() {
            _avanceLev = '${miles((l['levantados'] as num? ?? 0).toInt())} de ${miles((l['total'] as num).toInt())} lotes';
            _levCerrado = l['cerrado'] == true;
          });
        }
      }).catchError((_) {}); // sin avance si falla
    }
    final r = await Future.wait([
      pendientes('entrada'),
      pendientes('salida'),
      Api.get('/acomodo').then((a) => (a as Map)['enZonaMuerta'] as num?).then((v) => v?.toInt()).catchError((_) => null),
      Api.get('/embarque')
          .then<int?>((l) => (l as List).whereType<Map>().where((d) => d['embarcado'] == null).length)
          .catchError((_) => null),
    ]);
    if (!mounted) return;
    setState(() {
      _entradas = r[0];
      _salidas = r[1];
      _zonaMuerta = r[2];
      _embarcar = r[3];
    });
  }

  Future<void> _ir(Widget w) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    _contar();
  }

  @override
  Widget build(BuildContext context) {
    final u = Api.usuario;
    return RefreshIndicator(
      onRefresh: _contar,
      edgeOffset: 120,
      child: CustomScrollView(slivers: [
        SliverAppBar(
          pinned: true,
          expandedHeight: 168,
          backgroundColor: azul,
          actions: const [PendientesChip(), SucursalChip()],
          flexibleSpace: FlexibleSpaceBar(
            titlePadding: const EdgeInsetsDirectional.only(start: 16, bottom: 14),
            expandedTitleScale: 1.35,
            title: Text('Hola, ${(u?.nombre ?? '').split(' ').first}', style: cond(24, color: Colors.white)),
            background: const _FondoMarca(),
          ),
        ),
        SliverToBoxAdapter(
          child: Stack(children: [
            Container(height: 44, color: azul),
            Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 0), child: _resumen(u?.sucursalNombre ?? '')),
          ]),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
          sliver: SliverList.list(children: [
            Padding(padding: const EdgeInsets.only(left: 4, bottom: 10), child: Text('Cotejar', style: cond(22))),
            Row(children: [
              Expanded(
                  child: _Mosaico(Icons.move_to_inbox_rounded, 'Entradas', 'Recibir', _entradas,
                      () => _ir(const DocumentosScreen(tipo: 'entrada')))),
              const SizedBox(width: 12),
              Expanded(child: _Mosaico(Icons.shelves, 'Acomodar', 'A su lote', _zonaMuerta, () => _ir(const AcomodoScreen()))),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                  child: _Mosaico(
                      Icons.outbox_rounded, 'Salidas', 'Surtir', _salidas, () => _ir(const DocumentosScreen(tipo: 'salida')))),
              const SizedBox(width: 12),
              Expanded(
                  child: _Mosaico(Icons.local_shipping_rounded, 'Embarcar', 'Subir al camión', _embarcar,
                      () => _ir(const EmbarqueListaScreen()))),
            ]),
            if (!_levCerrado) ...[
              const SizedBox(height: 12),
              _Mosaico(Icons.fact_check_rounded, 'Levantamiento', 'Contar cada lote una vez', null,
                  () => _ir(const ContarScreen()),
                  oscuro: true, extra: _avanceLev),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _resumen(String sucursal) {
    Widget dato(int? n, String t) => Expanded(
          child: Column(children: [
            Text(n == null ? '–' : miles(n), style: cond(32, color: (n ?? 0) > 0 ? azul : gris, height: 1.1)),
            Text(t, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: gris, height: 1.1)),
          ]),
        );
    return Material(
      color: Colors.white,
      elevation: 2,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 16),
        child: Column(children: [
          Row(children: [
            const Icon(Icons.store_rounded, size: 18, color: gris),
            const SizedBox(width: 6),
            Expanded(child: Text(sucursal, style: const TextStyle(fontSize: 15, color: gris, fontWeight: FontWeight.w600))),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            dato(_entradas, 'Por recibir'),
            Container(width: 1, height: 36, color: linea),
            dato(_zonaMuerta, 'Zona muerta'),
            Container(width: 1, height: 36, color: linea),
            dato(_embarcar, 'Por subir'),
          ]),
        ]),
      ),
    );
  }
}

/// Fondo de la barra: logo y dibujo de piso de llanta (trazos diagonales al 8 %), pintado una sola vez.
class _FondoMarca extends StatelessWidget {
  const _FondoMarca();
  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        const RepaintBoundary(child: CustomPaint(painter: _Dibujo())),
        Positioned(
          left: 16,
          bottom: 60,
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
              child: Image.asset('assets/logo_n.png', width: 28, height: 28, cacheWidth: 84),
            ),
            const SizedBox(width: 10),
            Text('MULTILLANTAS NIETO', style: cond(16, color: Colors.white70, spacing: 1.5)),
          ]),
        ),
      ]);
}

class _Dibujo extends CustomPainter {
  const _Dibujo();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    // Bloques de banda de rodamiento: pares de trazos en V repetidos.
    for (double x = -size.height; x < size.width + size.height; x += 46) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height * 0.6, 0), p);
      canvas.drawLine(Offset(x + 20, size.height * 0.5), Offset(x + 44, size.height * 0.5 - 40), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Mosaico de proceso: blanco, redondo, ícono en círculo, conteo en píldora amarilla, se hunde al tocar.
class _Mosaico extends StatefulWidget {
  final IconData icono;
  final String titulo, detalle;
  final int? n;
  final VoidCallback onTap;
  final bool oscuro;
  final String? extra;
  const _Mosaico(this.icono, this.titulo, this.detalle, this.n, this.onTap, {this.oscuro = false, this.extra});
  @override
  State<_Mosaico> createState() => _MosaicoState();
}

class _MosaicoState extends State<_Mosaico> {
  bool _hundido = false;

  @override
  Widget build(BuildContext context) {
    final oscuro = widget.oscuro;
    final n = widget.n;
    return AnimatedScale(
      scale: _hundido ? 0.97 : 1,
      duration: const Duration(milliseconds: 100),
      child: Material(
        color: oscuro ? tinta : Colors.white,
        elevation: 1,
        shadowColor: Colors.black26,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          onHighlightChanged: (v) => setState(() => _hundido = v),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: oscuro
                ? Row(children: [
                    IconoCirculo(widget.icono, fondo: amarillo, color: tinta, tam: 48),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(widget.titulo, style: cond(24, color: Colors.white, height: 1.1)),
                        Text(widget.detalle, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 15, color: Colors.white70)),
                        if (widget.extra != null) Text(widget.extra!, style: cond(18, color: amarillo, height: 1.2)),
                      ]),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 28),
                  ])
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      IconoCirculo(widget.icono, tam: 44),
                      const Spacer(),
                      if (n != null && n > 0) Pill(miles(n)),
                    ]),
                    const SizedBox(height: 8),
                    Text(widget.titulo, style: cond(22, height: 1.1)),
                    Text(widget.detalle, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, color: gris)),
                  ]),
          ),
        ),
      ),
    );
  }
}
