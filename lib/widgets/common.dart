import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../zebra_channel_manager.dart';
import 'zebra_listener.dart';

/// Recibe escaneos del gatillo Zebra (intent de DataWedge o teclado) solo mientras su pantalla está al frente.
class ScanScope extends StatefulWidget {
  final void Function(String) onScan;
  final Widget child;
  /// false cuando la pantalla vive en una pestaña oculta (IndexedStack) y no debe recibir escaneos.
  final bool activo;
  const ScanScope({super.key, required this.onScan, required this.child, this.activo = true});
  @override
  State<ScanScope> createState() => _ScanScopeState();
}

class _ScanScopeState extends State<ScanScope> {
  String _ultimo = '';
  DateTime _cuando = DateTime(2000);

  @override
  void initState() {
    super.initState();
    ZebraChannelManager.addListener(_recibir);
  }

  @override
  void dispose() {
    ZebraChannelManager.removeListener(_recibir);
    super.dispose();
  }

  void _recibir(String code) {
    code = code.trim();
    if (!mounted || !widget.activo || code.isEmpty || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    // Si DataWedge manda intent y teclado a la vez, llega dos veces: se ignora el repetido inmediato.
    final ahora = DateTime.now();
    if (code == _ultimo && ahora.difference(_cuando).inMilliseconds < 400) return;
    _ultimo = code;
    _cuando = ahora;
    widget.onScan(code);
  }

  @override
  Widget build(BuildContext context) => ZebraScannerListener(onScan: _recibir, child: widget.child);
}

/// Vibración y sonido de cada respuesta: bien (1 toque + clic), aviso (2 medianos), error (3 fuertes + alerta).
void sentir(Tono t) {
  Future<void> repetir(int n, Future<void> Function() f) async {
    for (var i = 0; i < n; i++) {
      if (i > 0) await Future.delayed(const Duration(milliseconds: 140));
      await f();
    }
  }

  switch (t) {
    case Tono.ok:
      HapticFeedback.lightImpact();
      SystemSound.play(SystemSoundType.click);
    case Tono.aviso:
      repetir(2, HapticFeedback.mediumImpact);
    case Tono.error:
      SystemSound.play(SystemSoundType.alert);
      repetir(3, HapticFeedback.heavyImpact);
  }
}

void zumbidoError() => sentir(Tono.error);

Color colorTono(Tono t) => switch (t) { Tono.ok => verde, Tono.aviso => ambar, Tono.error => rojo };

/// Destello de pantalla completa (~250 ms) del color de la respuesta, con su vibración y sonido.
void destello(Tono t) {
  sentir(t);
  final overlay = navigatorKey.currentState?.overlay;
  if (overlay == null) return;
  final e = OverlayEntry(
      builder: (_) => IgnorePointer(child: ColoredBox(color: colorTono(t).withValues(alpha: 0.6), child: const SizedBox.expand())));
  overlay.insert(e);
  Future.delayed(const Duration(milliseconds: 250), e.remove);
}

void avisar(String msg, {bool error = false}) {
  if (error) zumbidoError();
  messengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(backgroundColor: error ? rojo : tinta, content: Text(msg)));
}

/// Placa de ubicación como la señal en piso: rótulo chico arriba, lugar en letra condensada gruesa.
class Placa extends StatelessWidget {
  final String rotulo, texto;
  final ColorPlaca color;
  final bool chica;
  const Placa({super.key, this.rotulo = '', required this.texto, this.color = ColorPlaca.amarilla, this.chica = false});

  @override
  Widget build(BuildContext context) {
    final (fondo, letra) = switch (color) {
      ColorPlaca.amarilla => (amarillo, Colors.black),
      ColorPlaca.roja => (rojo, Colors.white),
      ColorPlaca.gris => (linea, tinta),
    };
    return Container(
      padding: chica ? const EdgeInsets.symmetric(horizontal: 8, vertical: 3) : const EdgeInsets.fromLTRB(14, 8, 14, 10),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(chica ? 6 : 10),
        border: Border.all(color: Colors.black.withValues(alpha: 0.85), width: chica ? 1.5 : 3),
      ),
      child: chica
          ? Text(rotulo.isEmpty ? texto : '$rotulo  $texto', style: cond(15, color: letra, weight: FontWeight.w800))
          : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (rotulo.isNotEmpty) Text(rotulo, style: cond(16, color: letra, weight: FontWeight.w700, spacing: 1.5, height: 1.1)),
              Text(texto, style: cond(30, color: letra, weight: FontWeight.w900, height: 1.05)),
            ]),
    );
  }
}

/// Clave de la sucursal en chip amarillo para la barra.
class SucursalChip extends StatelessWidget {
  const SucursalChip({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Api.usuario?.sucursal ?? '';
    if (s.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(right: 12),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(color: amarillo, borderRadius: BorderRadius.circular(8)),
      child: Text(s, style: cond(18)),
    );
  }
}

/// Estado vacío o de error: qué pasó y qué hacer.
class Aviso extends StatelessWidget {
  final IconData icono;
  final String titulo, detalle;
  final String? boton;
  final VoidCallback? onBoton;
  final bool error;
  const Aviso({super.key, required this.icono, required this.titulo, this.detalle = '', this.boton, this.onBoton, this.error = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          IconoCirculo(icono, fondo: (error ? rojo : azul).withValues(alpha: 0.1), color: error ? rojo : azul, tam: 80),
          const SizedBox(height: 12),
          Text(titulo, textAlign: TextAlign.center, style: cond(26, color: error ? rojo : tinta)),
          if (detalle.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(detalle, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, color: gris)),
            ),
          if (boton != null)
            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: OutlinedButton.icon(onPressed: onBoton, icon: const Icon(Icons.refresh_rounded), label: Text(boton!)),
            ),
        ]),
      );
}

/// Explica un error de red o del servidor en palabras del operador.
String explicar(Object e) =>
    e is SinConexion ? 'Sin conexión. Revisa el wifi y desliza hacia abajo para reintentar.' : '$e';

/// Hoja con botones grandes para elegir un motivo.
Future<String?> elegirMotivo(BuildContext context, String titulo, List<String> motivos, {Widget? encabezado}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(titulo, style: cond(26)),
          ?encabezado,
          const SizedBox(height: 12),
          for (final m in motivos)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft, padding: const EdgeInsets.symmetric(horizontal: 18)),
                onPressed: () => Navigator.pop(ctx, m),
                child: Text(m),
              ),
            ),
        ]),
      ),
    );

/// Hoja con teclado para capturar una cantidad. Pide confirmar si pasa de [confirmarArriba].
Future<int?> pedirCantidad(BuildContext context,
    {required String titulo,
    String detalle = '',
    int inicial = 0,
    int? maximo,
    int? confirmarArriba,
    String accion = 'Confirmar'}) async {
  var n = inicial > 0 ? '$inicial' : '';
  final r = await showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final v = int.tryParse(n) ?? 0;
        final pasa = maximo != null && v > maximo;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(titulo, style: cond(24)),
            if (detalle.isNotEmpty) Text(detalle, style: const TextStyle(fontSize: 16, color: gris)),
            Text(n.isEmpty ? '0' : n, textAlign: TextAlign.center, style: cond(64, color: pasa ? rojo : azul, height: 1.1)),
            if (pasa)
              Text('Máximo $maximo',
                  textAlign: TextAlign.center, style: const TextStyle(color: rojo, fontSize: 16, fontWeight: FontWeight.w700)),
            Keypad(
              onDigit: (d) => set(() => n = n.length < 4 ? (n + d).replaceFirst(RegExp(r'^0+'), '') : n),
              onBorrar: () => set(() => n = n.isEmpty ? '' : n.substring(0, n.length - 1)),
            ),
            const SizedBox(height: 10),
            ElevatedButton(
                onPressed: v == 0 || pasa ? null : () => Navigator.pop(ctx, v), child: Text('$accion${v == 0 ? '' : ' $v'}')),
          ]),
        );
      },
    ),
  );
  if (r == null || confirmarArriba == null || r <= confirmarArriba || !context.mounted) return r;
  final si = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('¿Son $r piezas?', style: cond(28)),
      content: const Text('Revisa que la cantidad sea correcta antes de registrarla.', style: TextStyle(fontSize: 17)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Corregir')),
        ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Sí, $r')),
      ],
    ),
  );
  return si == true ? r : null;
}

/// "N por enviar" en la barra; tocarlo reintenta ya.
class PendientesChip extends StatelessWidget {
  const PendientesChip({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: Api.pendientes,
        builder: (_, n, _) => n == 0
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ActionChip(
                  backgroundColor: amarillo,
                  side: BorderSide.none,
                  avatar: const Icon(Icons.cloud_upload_rounded, color: tinta, size: 18),
                  label: Text('$n por enviar', style: const TextStyle(color: tinta, fontWeight: FontWeight.w700)),
                  onPressed: Api.enviarCola,
                ),
              ),
      );
}

class Keypad extends StatelessWidget {
  final void Function(String) onDigit;
  final VoidCallback onBorrar;
  const Keypad({super.key, required this.onDigit, required this.onBorrar});

  @override
  Widget build(BuildContext context) {
    Widget tecla(String t, {VoidCallback? onTap, Widget? child}) => Expanded(
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: SizedBox(
              height: 64,
              child: Material(
                color: panel,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: onTap ?? () => onDigit(t),
                  child: Center(
                      child: child ?? Text(t, style: cond(32))),
                ),
              ),
            ),
          ),
        );
    return Column(children: [
      for (final fila in [
        ['1', '2', '3'],
        ['4', '5', '6'],
        ['7', '8', '9']
      ])
        Row(children: [for (final d in fila) tecla(d)]),
      Row(children: [
        const Expanded(child: SizedBox()),
        tecla('0'),
        tecla('', onTap: onBorrar, child: const Icon(Icons.backspace_rounded, size: 28)),
      ]),
    ]);
  }
}

/// Respaldo por cámara cuando no hay gatillo Zebra.
Future<String?> leerConCamara(BuildContext context) => Navigator.of(context).push<String>(MaterialPageRoute(
      builder: (ctx) {
        var listo = false;
        return Scaffold(
          appBar: AppBar(title: const Text('Escanear con cámara')),
          body: MobileScanner(onDetect: (c) {
            final v = c.barcodes.isEmpty ? null : c.barcodes.first.rawValue;
            if (v != null && v.isNotEmpty && !listo) {
              listo = true;
              Navigator.of(ctx).pop(v);
            }
          }),
        );
      },
    ));

/// Hoja de pantalla completa con buscador. [item] da (título, detalle) de cada resultado;
/// [alElegir] corre antes de cerrar (si falla, el error se muestra en la hoja).
Future<T?> hojaBuscador<T>(
  BuildContext context, {
  required String titulo,
  String? subtitulo,
  required String pista,
  required Future<List<T>> Function(String q) buscar,
  required (String, String) Function(T) item,
  Future<void> Function(T)? alElegir,
  bool buscarAlEscribir = true,
}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => _HojaBuscador<T>(
          titulo: titulo,
          subtitulo: subtitulo,
          pista: pista,
          buscar: buscar,
          item: item,
          alElegir: alElegir,
          alEscribir: buscarAlEscribir),
    );

class _HojaBuscador<T> extends StatefulWidget {
  final String titulo, pista;
  final String? subtitulo;
  final Future<List<T>> Function(String) buscar;
  final (String, String) Function(T) item;
  final Future<void> Function(T)? alElegir;
  final bool alEscribir;
  const _HojaBuscador(
      {super.key,
      required this.titulo,
      this.subtitulo,
      required this.pista,
      required this.buscar,
      required this.item,
      this.alElegir,
      required this.alEscribir});
  @override
  State<_HojaBuscador<T>> createState() => _HojaBuscadorState<T>();
}

class _HojaBuscadorState<T> extends State<_HojaBuscador<T>> {
  List<T> _res = [];
  String? _error;
  bool _cargando = false;

  @override
  void initState() {
    super.initState();
    if (widget.alEscribir) _correr(() => _buscar(''));
  }

  Future<void> _correr(Future<void> Function() f) async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      await f();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _buscar(String q) async {
    final r = await widget.buscar(q.trim());
    if (mounted) setState(() => _res = r);
  }

  void _elegir(T t) => _correr(() async {
        await widget.alElegir?.call(t);
        if (mounted) Navigator.pop(context, t);
      });

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 0),
            child: Row(children: [
              Expanded(
                  child: Text(widget.titulo, style: cond(26))),
              IconButton(icon: const Icon(Icons.close, size: 30), onPressed: () => Navigator.pop(context)),
            ]),
          ),
          if (widget.subtitulo != null)
            Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(widget.subtitulo!)),
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              autofocus: !widget.alEscribir,
              style: const TextStyle(fontSize: 18),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(hintText: widget.pista, prefixIcon: const Icon(Icons.search)),
              onChanged: widget.alEscribir ? (q) => _correr(() => _buscar(q)) : null,
              onSubmitted: (q) => _correr(() => _buscar(q)),
            ),
          ),
          if (_cargando) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_error!, style: const TextStyle(color: rojo, fontSize: 17))),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              itemCount: _res.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final (t, d) = widget.item(_res[i]);
                return ListTile(
                  minVerticalPadding: 14,
                  title: Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                  subtitle: Text(d, style: const TextStyle(fontSize: 15)),
                  onTap: _cargando ? null : () => _elegir(_res[i]),
                );
              },
            ),
          ),
        ]),
      );
}

Future<Ubicacion?> elegirUbicacion(BuildContext context, List<Ubicacion> ubicaciones) => hojaBuscador<Ubicacion>(
      context,
      titulo: 'Elige la ubicación',
      pista: 'Buscar (zona, lote, código)',
      buscar: (q) async {
        final n = q.toUpperCase();
        return ubicaciones
            .where((u) => n.isEmpty || u.codigo.toUpperCase().contains(n) || u.nombre.toUpperCase().contains(n))
            .toList();
      },
      item: (u) => (u.nombre, u.codigo),
    );

/// Liga un código de etiqueta desconocido a un artículo. Regresa el artículo si se guardó.
Future<Articulo?> vincularCodigo(BuildContext context, String codigo) => hojaBuscador<Articulo>(
      context,
      titulo: 'Vincular a un artículo',
      subtitulo: 'Código $codigo. Busca la llanta por clave o medida y tócala.',
      pista: 'Clave o medida (205/55R16)',
      buscarAlEscribir: false,
      buscar: (q) async => q.isEmpty ? <Articulo>[] : await Api.buscar(q),
      item: (a) => (a.desc, '${a.medida}  ·  ${a.marca}  ·  ${a.clave}'),
      alElegir: (a) => Api.post('/articulos/${Uri.encodeComponent(a.clave)}/codigos', {'codigo': codigo}),
    );

/// Hoja roja con una acción principal y "Apartar" (no registra nada). true = acción principal.
Future<bool> decidir(BuildContext context, String titulo, String detalle, String accion) async {
  final r = await showModalBottomSheet<bool>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.error_rounded, color: rojo, size: 32),
          const SizedBox(width: 8),
          Expanded(child: Text(titulo, style: cond(26, color: rojo))),
        ]),
        const SizedBox(height: 6),
        Text(detalle, style: const TextStyle(fontSize: 17)),
        const SizedBox(height: 16),
        ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text(accion)),
        const SizedBox(height: 10),
        OutlinedButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Apartar')),
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text('Apartar: no se registra; deja la llanta a un lado.', textAlign: TextAlign.center, style: TextStyle(color: gris)),
        ),
      ]),
    ),
  );
  return r == true;
}

/// Código que nadie reconoce: ofrece vincularlo (regresa el artículo) o apartar (null).
Future<Articulo?> noReconocido(BuildContext context, String codigo) async {
  final si = await decidir(context, 'Código no reconocido', 'Nadie ha ligado el código $codigo a un artículo.', 'Vincular a un artículo');
  if (!si || !context.mounted) return null;
  return vincularCodigo(context, codigo);
}

/// Grupo de filas estilo ajustes: tarjeta blanca redondeada con divisores con sangría.
class Grupo extends StatelessWidget {
  final List<Widget> children;
  final double sangria;
  final EdgeInsetsGeometry margin;
  const Grupo({super.key, required this.children, this.sangria = 72, this.margin = const EdgeInsets.symmetric(vertical: 6)});

  @override
  Widget build(BuildContext context) => Card(
        margin: margin,
        child: Column(children: [
          for (final (i, c) in children.indexed) ...[
            if (i > 0) Divider(indent: sangria),
            c,
          ],
        ]),
      );
}

/// Ícono en círculo de color (avatar de fila o de mosaico).
class IconoCirculo extends StatelessWidget {
  final IconData icono;
  final Color fondo, color;
  final double tam;
  const IconoCirculo(this.icono, {super.key, this.fondo = azul, this.color = Colors.white, this.tam = 40});

  @override
  Widget build(BuildContext context) => Container(
        width: tam,
        height: tam,
        decoration: BoxDecoration(color: fondo, shape: BoxShape.circle),
        child: Icon(icono, color: color, size: tam * 0.55),
      );
}

/// Píldora de conteo (amarilla para pendientes).
class Pill extends StatelessWidget {
  final String texto;
  final Color fondo, letra;
  const Pill(this.texto, {super.key, this.fondo = amarillo, this.letra = tinta});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(20)),
        child: Text(texto, style: cond(18, color: letra, height: 1.3)),
      );
}

/// Barra blanca fija abajo con sombra, para la acción principal de la pantalla.
class BarraInferior extends StatelessWidget {
  final Widget child;
  const BarraInferior({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        elevation: 3,
        shadowColor: Colors.black38,
        child: SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 10), child: child)),
      );
}

/// Avance dentro de la barra azul: "18 / 45 piezas" y barra amarilla.
PreferredSizeWidget progresoEnBarra(int hechas, int total, String sufijo, {String? detalle}) => PreferredSize(
      preferredSize: const Size.fromHeight(58),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Text(detalle ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, color: Colors.white70)),
            ),
            Text(miles(hechas), style: cond(26, color: amarillo, height: 1)),
            Text(' / ${miles(total)} $sufijo', style: cond(18, color: Colors.white, weight: FontWeight.w700)),
          ]),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : (hechas / total).clamp(0.0, 1.0),
              minHeight: 10,
              backgroundColor: Colors.white24,
              color: amarillo,
            ),
          ),
        ]),
      ),
    );
