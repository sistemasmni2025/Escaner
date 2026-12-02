import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'documentos.dart' show buscarUbicacion, colorAvance;

const motivosDanada = ['Ponchada o cortada', 'Golpe o deformación', 'Rin o talón dañado', 'Mojada o sucia', 'Otro'];
const motivosFaltanEntrada = ['No llegaron', 'Llegan en otro envío', 'Error en el documento'];
const motivosFaltanSalida = ['Sin existencia física', 'Dañadas', 'Se completa después'];

int _n(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

/// Lo que muestra la tarjeta principal después de cada escaneo o acción.
class Lectura {
  final Tono? tono; // null = esperando escaneo
  final String estado;
  final String? medida, detalle, cuenta, mensaje, clave;
  final (String, String, ColorPlaca)? placa;
  const Lectura({this.tono, this.estado = '', this.medida, this.detalle, this.cuenta, this.mensaje, this.clave, this.placa});

  static const vacio = Lectura();

  factory Lectura.deEscaneo(String tipo, Map r) {
    final a = r['articulo'] as Map?;
    final l = r['linea'] as Map?;
    final res = '${r['resultado']}';
    final cuenta = l == null ? null : '${_n(l['hecho'])} de ${_n(l['esperado'])}';
    final msg = r['mensaje'] == null ? null : '${r['mensaje']}';
    return Lectura(
      tono: tonoDeResultado(res),
      estado: switch (res) {
        'ok' => 'Bien',
        'sobra' => 'Sobra',
        'fuera' => 'No viene en este documento',
        'no_reconocido' => 'Código no reconocido',
        _ => 'No se registró',
      },
      medida: a?['medida'] == null ? null : '${a!['medida']}',
      detalle: a == null ? null : [a['desc'], a['marca']].where((x) => x != null && '$x'.isNotEmpty).join('  ·  '),
      cuenta: cuenta,
      mensaje: msg == cuenta ? null : msg,
      clave: (res == 'ok' || res == 'sobra') && a != null ? '${a['clave']}' : null,
      placa: placaDeEscaneo(tipo, r),
    );
  }
}

class CotejoScreen extends StatefulWidget {
  final String tipo, folio; // tipo: entrada | salida
  const CotejoScreen({super.key, required this.tipo, required this.folio});
  @override
  State<CotejoScreen> createState() => _CotejoScreenState();
}

class _CotejoScreenState extends State<CotejoScreen> {
  Map? _doc;
  String? _error;
  List<Ubicacion> _ubics = [];
  Ubicacion? _tomandoDe;
  Lectura _hero = Lectura.vacio;
  final _scroll = ScrollController();
  final _fila = <String>[]; // escaneos por procesar, en orden
  bool _procesando = false, _terminando = false;

  bool get _entrada => widget.tipo == 'entrada';
  String get _ruta => '/cotejo/${widget.tipo}/${Uri.encodeComponent(widget.folio)}';
  List<Map> get _lineas => (_doc?['lineas'] as List? ?? []).cast<Map>();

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

  // ---- Escaneo ----

  void _onScan(String code) {
    if (_doc == null || _terminando) return;
    _fila.add(code);
    _procesar();
  }

  Future<void> _procesar() async {
    if (_procesando) return;
    _procesando = true;
    try {
      while (_fila.isNotEmpty && mounted) {
        final code = _fila.removeAt(0);
        final u = buscarUbicacion(code, _ubics);
        if (u != null) {
          if (_entrada) {
            _mostrar(Lectura(
                tono: Tono.aviso,
                estado: 'Eso es una ubicación',
                mensaje: 'Aquí escanea llantas. Para llevarlas a su lote usa Acomodar.'));
          } else {
            setState(() => _tomandoDe = u);
            _mostrar(Lectura(tono: Tono.ok, estado: 'Tomando de', placa: ('', textoPlaca(u.nombre), ColorPlaca.amarilla)));
          }
          continue;
        }
        await _escanear(code);
      }
    } finally {
      _procesando = false;
    }
  }

  Future<void> _escanear(String codigo, {int cantidad = 1, bool forzar = false}) async {
    Map? r;
    try {
      r = await Api.enviar('/cotejo/escaneo', {
        'tipo': widget.tipo,
        'folio': widget.folio,
        'codigo': codigo,
        'cantidad': cantidad,
        if (!_entrada && _tomandoDe != null) 'ubicacion': _tomandoDe!.codigo,
        if (forzar) 'forzar': true,
      });
    } catch (e) {
      if (mounted) _mostrar(Lectura(tono: Tono.error, estado: 'No se registró', medida: codigo, mensaje: explicar(e)));
      return;
    }
    if (!mounted) return;
    if (r == null) {
      _mostrar(Lectura(tono: Tono.aviso, estado: 'Sin señal', medida: codigo, mensaje: 'Guardado, se enviará solo.'));
      return;
    }
    _mostrar(Lectura.deEscaneo(widget.tipo, r));
    _cargar();
    if (r['resultado'] == 'fuera') {
      final si = await decidir(context, 'No viene en este documento', '$codigo\n${r['mensaje'] ?? ''}', 'Recibir como sobrante');
      if (si && mounted) await _escanear(codigo, cantidad: cantidad, forzar: true);
    } else if (r['resultado'] == 'no_reconocido') {
      final a = await noReconocido(context, codigo);
      if (a != null && mounted) await _escanear(codigo, cantidad: cantidad);
    }
  }

  // ---- Acciones sobre una partida ----

  Future<void> _quitar(String clave, String? medida) async {
    try {
      final r = await Api.enviar('/cotejo/quitar', {'tipo': widget.tipo, 'folio': widget.folio, 'clave': clave});
      final l = r?['linea'] as Map?;
      if (!mounted) return;
      _mostrar(Lectura(
        tono: Tono.aviso,
        estado: r == null ? 'Sin señal: se quitará al volver' : 'Se quitó 1',
        medida: medida,
        cuenta: l == null ? null : '${_n(l['hecho'])} de ${_n(l['esperado'])}',
      ));
      _cargar();
    } catch (e) {
      if (mounted) _mostrar(Lectura(tono: Tono.error, estado: 'No se quitó', medida: medida, mensaje: explicar(e)));
    }
  }

  Future<void> _danada(String clave, String? medida) async {
    final motivo = await elegirMotivo(context, '¿Qué tiene la llanta?', motivosDanada,
        encabezado: Text('Va al apartado de dañadas${medida == null ? '' : ' · $medida'}', style: const TextStyle(fontSize: 16, color: gris)));
    if (motivo == null || !mounted) return;
    try {
      final r = await Api.enviar(
          '/cotejo/danada', {'tipo': widget.tipo, 'folio': widget.folio, 'clave': clave, 'motivo': motivo, 'cantidad': 1});
      final l = r?['linea'] as Map?;
      if (!mounted) return;
      _mostrar(Lectura(
        tono: Tono.aviso,
        estado: r == null ? 'Sin señal: dañada guardada' : 'Dañada: $motivo',
        medida: medida,
        cuenta: l == null ? null : '${_n(l['hecho'])} de ${_n(l['esperado'])}',
        mensaje: r?['mensaje'] == null ? null : '${r!['mensaje']}',
        placa: _danadasPlaca,
      ));
      _cargar();
    } catch (e) {
      if (mounted) _mostrar(Lectura(tono: Tono.error, estado: 'No se registró', medida: medida, mensaje: explicar(e)));
    }
  }

  (String, String, ColorPlaca)? get _danadasPlaca {
    final d = _doc?['danadas'];
    return d is Map && d['nombre'] != null ? ('LLÉVALA A', textoPlaca('${d['nombre']}'), ColorPlaca.gris) : null;
  }

  Future<void> _hojaPartida(Map l) async {
    final clave = '${l['clave']}', medida = '${l['medida'] ?? ''}';
    final hecho = _n(l['hecho']);
    final accion = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(medida, style: cond(34, height: 1.1)),
          Text('${l['desc'] ?? ''}', style: const TextStyle(fontSize: 16)),
          Text('$clave  ·  $hecho de ${_n(l['esperado'])}', style: const TextStyle(fontSize: 16, color: gris)),
          const SizedBox(height: 16),
          ElevatedButton.icon(
              onPressed: () => Navigator.pop(ctx, 'varias'), icon: const Icon(Icons.add_rounded), label: const Text('Varias')),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: hecho > 0 ? () => Navigator.pop(ctx, 'quitar') : null,
                icon: const Icon(Icons.remove_rounded),
                label: const Text('Quitar 1'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => Navigator.pop(ctx, 'danada'),
                icon: const Icon(Icons.report_rounded),
                label: const Text('Dañada'),
              ),
            ),
          ]),
        ]),
      ),
    );
    if (!mounted) return;
    switch (accion) {
      case 'varias':
        final n = await pedirCantidad(context,
            titulo: '¿Cuántas iguales?', detalle: '$medida  ·  $clave', confirmarArriba: 10, accion: 'Registrar');
        if (n != null && mounted) await _escanear(clave, cantidad: n);
      case 'quitar':
        await _quitar(clave, medida);
      case 'danada':
        await _danada(clave, medida);
    }
  }

  // ---- Terminar ----

  Future<void> _terminar({String? motivo}) async {
    if (motivo == null) {
      final si = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(_entrada ? '¿Terminar recepción?' : '¿Terminar surtido?', style: cond(28)),
          content: Text('${widget.folio} se cierra con lo escaneado.', style: const TextStyle(fontSize: 17)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Seguir cotejando')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Terminar')),
          ],
        ),
      );
      if (si != true || !mounted) return;
    }
    setState(() => _terminando = true);
    try {
      await Api.enviarCola();
      if (Api.pendientes.value > 0) {
        throw ApiError(0, 'Hay ${Api.pendientes.value} escaneos sin enviar. Busca señal y vuelve a intentar.');
      }
      final r = await Api.post('$_ruta/terminar', {'motivo': ?motivo}) as Map;
      if (!mounted) return;
      Navigator.pushReplacement(
          context, MaterialPageRoute(builder: (_) => ResultadoCotejoScreen(tipo: widget.tipo, folio: widget.folio, r: r)));
    } on ApiError catch (e) {
      final faltan = e.data is Map ? (e.data as Map)['faltan'] : null;
      if (e.status == 400 && faltan != null && motivo == null && mounted) {
        setState(() => _terminando = false);
        final m = await elegirMotivo(context, '¿Por qué faltan?', _entrada ? motivosFaltanEntrada : motivosFaltanSalida,
            encabezado: listaFaltan(faltan));
        if (m != null && mounted) await _terminar(motivo: m);
        return;
      }
      if (mounted) _mostrar(Lectura(tono: Tono.error, estado: 'No se terminó', mensaje: e.mensaje));
    } catch (e) {
      if (mounted) _mostrar(Lectura(tono: Tono.error, estado: 'No se terminó', mensaje: explicar(e)));
    } finally {
      if (mounted) setState(() => _terminando = false);
    }
  }

  // ---- Pantalla ----

  @override
  Widget build(BuildContext context) {
    final d = _doc;
    return ScanScope(
      onScan: _onScan,
      child: Scaffold(
        appBar: AppBar(
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.folio, style: cond(24, color: Colors.white, height: 1.1)),
            Text(_entrada ? 'Cotejar entrada' : 'Cotejar salida', style: const TextStyle(fontSize: 14, color: Colors.white70)),
          ]),
          bottom: d == null ? null : progresoEnBarra(_n(d['hechas']), _n(d['piezas']), 'piezas', detalle: '${d['lugar'] ?? ''}'),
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
          ],
        ),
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
                      if (!_entrada) _bannerTomando(),
                      TarjetaLectura(
                        lectura: _hero,
                        detalleVacio: _entrada ? 'Cada escaneo es una pieza' : 'Cada escaneo es una pieza que sale',
                        acciones: _hero.clave == null
                            ? const []
                            : [
                                ('Dañada', Icons.report_rounded, () => _danada(_hero.clave!, _hero.medida)),
                                ('Quitar', Icons.undo_rounded, () => _quitar(_hero.clave!, _hero.medida)),
                              ],
                      ),
                      if (_error != null)
                        Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: rojo, fontSize: 16))),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 20, 4, 6),
                        child: Text('Partidas  ${_lineas.length}', style: cond(22)),
                      ),
                      for (final l in _lineas) _partida(l),
                    ]),
                  ),
                ),
              ]),
        bottomNavigationBar: d == null
            ? null
            : BarraInferior(child: ElevatedButton.icon(
                    onPressed: _terminando ? null : () => _terminar(),
                    icon: _terminando
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 3))
                        : const Icon(Icons.flag_rounded),
                    label: Text(_entrada ? 'Terminar recepción' : 'Terminar surtido'),
                  )),
      ),
    );
  }

  Widget _bannerTomando() => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: _tomandoDe == null
            ? Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(radioTarjeta)),
                child: const Row(children: [
                  Icon(Icons.place_rounded, color: gris),
                  SizedBox(width: 8),
                  Expanded(
                      child: Text('Opcional: escanea el lote de donde tomas', style: TextStyle(fontSize: 16, color: gris))),
                ]),
              )
            : Row(children: [
                Expanded(child: Placa(rotulo: 'TOMANDO DE', texto: textoPlaca(_tomandoDe!.nombre))),
                IconButton(
                  iconSize: 32,
                  tooltip: 'Dejar de tomar de este lote',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => setState(() => _tomandoDe = null),
                ),
              ]),
      );

  Widget _partida(Map l) {
    final hecho = _n(l['hecho']), esperado = _n(l['esperado']), danadas = _n(l['danadas']);
    final destino = l['destino'];
    final tomar = (l['tomarDe'] as List? ?? []).whereType<Map>().toList();
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _hojaPartida(l),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${l['medida'] ?? ''}', style: cond(26, height: 1.1)),
                  Text('${l['desc'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15)),
                  Text([l['marca'], l['clave']].where((x) => x != null && '$x'.isNotEmpty).join('  ·  '),
                      style: const TextStyle(fontSize: 14, color: gris)),
                ]),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                decoration: BoxDecoration(color: colorAvance(hecho, esperado), borderRadius: BorderRadius.circular(10)),
                child: Text('$hecho / $esperado', style: cond(26, color: Colors.white)),
              ),
            ]),
            if (danadas > 0 || l['fueraDoc'] == true)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(spacing: 6, children: [
                  if (l['fueraDoc'] == true) _badge('Fuera de documento', rojo),
                  if (danadas > 0) _badge('$danadas ${danadas == 1 ? 'dañada' : 'dañadas'}', rojo),
                ]),
              ),
            if (_entrada && destino is Map && destino['nombre'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Placa(rotulo: 'VA A', texto: textoPlaca('${destino['nombre']}'), chica: true),
              ),
            if (!_entrada)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  const Text('Tomar de', style: TextStyle(fontSize: 14, color: gris, fontWeight: FontWeight.w700)),
                  if (tomar.isEmpty) const Placa(texto: 'SIN UBICACIÓN REGISTRADA', color: ColorPlaca.gris, chica: true),
                  for (final t in tomar) Placa(texto: '${textoPlaca('${t['nombre']}')} · ${_n(t['cantidad'])}', chica: true),
                ]),
              ),
          ]),
        ),
      ),
    );
  }
}

Widget _badge(String t, Color c) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(border: Border.all(color: c, width: 1.5), borderRadius: BorderRadius.circular(6)),
      child: Text(t, style: TextStyle(fontSize: 14, color: c, fontWeight: FontWeight.w700)),
    );

class ResultadoCotejoScreen extends StatelessWidget {
  final String tipo, folio;
  final Map r;
  const ResultadoCotejoScreen({super.key, required this.tipo, required this.folio, required this.r});

  @override
  Widget build(BuildContext context) {
    final res = r['resumen'] as Map? ?? {};
    final completo = r['resultado'] == 'completo';
    int cuantos(dynamic v) => v is List ? v.length : _n(v);
    Widget dato(String t, dynamic v, Color c) => Expanded(
          child: Container(
            margin: const EdgeInsets.all(4),
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(radioTarjeta), boxShadow: sombra),
            child: Column(children: [
              Text('${cuantos(v)}', style: cond(40, color: cuantos(v) == 0 ? gris : c, height: 1.1)),
              Text(t, style: const TextStyle(fontSize: 16, color: gris)),
            ]),
          ),
        );
    Widget lista(String t, dynamic v) => v is! List || v.isEmpty
        ? const SizedBox.shrink()
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: const EdgeInsets.fromLTRB(4, 16, 4, 4), child: Text(t, style: cond(22))),
            for (final x in v.whereType<Map>())
              Card(
                child: ListTile(
                  title: Text('${x['medida'] ?? x['clave'] ?? ''}', style: cond(22)),
                  subtitle: Text('${x['desc'] ?? ''}  ·  ${_n(x['hecho'])} de ${_n(x['esperado'])}'),
                ),
              ),
          ]);
    return Scaffold(
      appBar: AppBar(title: Text(folio), automaticallyImplyLeading: false),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: completo ? verde : ambar, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            Icon(completo ? Icons.check_circle_rounded : Icons.warning_rounded, size: 44, color: completo ? Colors.white : tinta),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                  completo
                      ? (tipo == 'entrada' ? 'Recibido completo' : 'Surtido completo')
                      : (tipo == 'entrada' ? 'Recibido con diferencias' : 'Surtido con diferencias'),
                  style: cond(30, color: completo ? Colors.white : tinta, height: 1.1)),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        Row(children: [dato('Cuadran', res['cuadran'], verde), dato('Faltan', res['faltan'], rojo)]),
        Row(children: [dato('Sobran', res['sobran'], ambar), dato('Dañadas', res['danadas'], rojo)]),
        lista('Faltan', res['faltan']),
        lista('Sobran', res['sobran']),
        lista('Dañadas', res['danadas']),
      ]),
      bottomNavigationBar: BarraInferior(child: ElevatedButton(onPressed: () => Navigator.pop(context), child: const Text('Listo'))),
    );
  }
}

/// Piezas que faltan en una línea, venga como cotejo (esperado/hecho) o embarque (surtido/embarcado).
int faltanDe(Map x) => x.containsKey('surtido')
    ? _n(x['surtido']) - _n(x['embarcado'])
    : x.containsKey('esperado')
        ? _n(x['esperado']) - _n(x['hecho'])
        : _n(x['faltan'] ?? x['cantidad']);

Widget listaFaltan(dynamic faltan) {
  if (faltan is! List) {
    return Text('Faltan ${_n(faltan)} piezas', style: cond(22, color: rojo));
  }
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    for (final x in faltan.whereType<Map>())
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Text('${faltanDe(x)}', style: cond(26, color: rojo)),
          const SizedBox(width: 10),
          Expanded(child: Text('${x['medida'] ?? ''}  ${x['desc'] ?? x['clave'] ?? ''}', style: const TextStyle(fontSize: 16))),
        ]),
      ),
  ]);
}

/// Tarjeta principal: espera de escaneo o la última respuesta. Franja de color arriba (estado y cuenta), cuerpo blanco.
class TarjetaLectura extends StatelessWidget {
  final Lectura lectura;
  final String tituloVacio, detalleVacio;
  final List<(String, IconData, VoidCallback)> acciones;
  const TarjetaLectura(
      {super.key, required this.lectura, this.tituloVacio = 'Escanea una llanta', this.detalleVacio = '', this.acciones = const []});

  @override
  Widget build(BuildContext context) {
    final h = lectura;
    if (h.tono == null) {
      return Card(
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
          child: Column(children: [
            IconoCirculo(Icons.barcode_reader, fondo: azul.withValues(alpha: 0.1), color: azul, tam: 88),
            const SizedBox(height: 12),
            Text(tituloVacio, textAlign: TextAlign.center, style: cond(32, height: 1.1)),
            if (detalleVacio.isNotEmpty)
              Text(detalleVacio, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, color: gris)),
          ]),
        ),
      );
    }
    final color = colorTono(h.tono!);
    final letra = h.tono == Tono.aviso ? tinta : Colors.white;
    final icono = switch (h.tono!) {
      Tono.ok => Icons.check_circle_rounded,
      Tono.aviso => Icons.warning_rounded,
      Tono.error => Icons.cancel_rounded,
    };
    final soloMensaje = h.medida == null && h.placa == null;
    return Card(
      margin: EdgeInsets.zero,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: color,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(children: [
            Icon(icono, color: letra, size: 28),
            const SizedBox(width: 8),
            Expanded(child: Text(h.estado.toUpperCase(), style: cond(21, color: letra, spacing: 0.5, height: 1.1))),
            if (h.cuenta != null) Text(h.cuenta!, style: cond(28, color: letra, height: 1)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (h.medida != null) Text(h.medida!, style: cond(46, height: 1.05)),
            if (h.detalle != null && h.detalle!.isNotEmpty)
              Text(h.detalle!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, color: gris)),
            if (h.mensaje != null)
              Padding(
                padding: EdgeInsets.only(top: soloMensaje ? 0 : 6),
                child: Text(h.mensaje!,
                    style: TextStyle(
                        fontSize: h.tono == Tono.error ? 22 : 18,
                        fontWeight: FontWeight.w700,
                        color: h.tono == Tono.error ? rojo : tinta)),
              ),
            if (h.placa != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: SizedBox(width: double.infinity, child: Placa(rotulo: h.placa!.$1, texto: h.placa!.$2, color: h.placa!.$3)),
              ),
            if (acciones.isNotEmpty) ...[
              const SizedBox(height: 14),
              Row(children: [
                for (final (i, (t, ic, f)) in acciones.indexed) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: tonal(t == 'Dañada' ? rojo : azul),
                      onPressed: f,
                      icon: Icon(ic),
                      label: Text(t),
                    ),
                  ),
                ],
              ]),
            ],
          ]),
        ),
      ]),
    );
  }
}
