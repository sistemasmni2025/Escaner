import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'documentos.dart' show buscarUbicacion;

int _n(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

/// Conteo cíclico ciego por lote: nunca se muestra lo que dice el sistema mientras se cuenta.
class ContarScreen extends StatefulWidget {
  const ContarScreen({super.key});
  @override
  State<ContarScreen> createState() => _ContarScreenState();
}

class _ContarScreenState extends State<ContarScreen> {
  List<Ubicacion> _ubics = [];
  Map? _lote; // { codigo, nombre, tipo, levantado, reabierto, modo: arranque|reconteo }
  Map? _cerrado; // lote ya levantado que se escaneó: no se deja contar
  Tally _tally = Tally();
  String? _ultima; // clave del último escaneo, para resaltarla
  String? _aviso;
  Tono _tono = Tono.ok;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    Api.ubicaciones().then((l) => mounted ? setState(() => _ubics = l) : null).catchError((_) => null);
  }

  void _decir(Tono t, String m) {
    destello(t);
    setState(() {
      _tono = t;
      _aviso = m;
    });
  }

  Future<void> _onScan(String code) async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      final u = buscarUbicacion(code, _ubics);
      if (u != null) {
        await _escaneoDeLote(u);
      } else if (_lote == null) {
        _decir(Tono.aviso, 'Primero escanea la etiqueta del lote.');
      } else {
        await _llanta(code);
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _escaneoDeLote(Ubicacion u) async {
    if (_lote != null) {
      if (normCodigo('${_lote!['codigo']}') == normCodigo(u.codigo)) {
        _decir(Tono.aviso, 'Ya estás contando este lote.');
        return;
      }
      final si = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('¿Terminar este conteo y empezar otro?', style: cond(26)),
          content: Text('Se envía lo contado en ${textoPlaca('${_lote!['nombre']}')} (${_tally.total} piezas) y empiezas ${textoPlaca(u.nombre)}.',
              style: const TextStyle(fontSize: 17)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Seguir aquí')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Terminar y empezar')),
          ],
        ),
      );
      if (si != true || !mounted) return;
      if (!await _enviar(mostrarResultado: false)) return;
    }
    await _abrirLote(u.codigo);
  }

  Future<void> _abrirLote(String codigo) async {
    try {
      final l = await Api.get('/conteo/${Uri.encodeComponent(codigo)}') as Map;
      if (!mounted) return;
      final cerrado = l['modo'] == 'cerrado';
      setState(() {
        _lote = cerrado ? null : l;
        _cerrado = cerrado ? l : null;
        _tally = Tally();
        _ultima = null;
        _aviso = null;
      });
      if (cerrado) {
        sentir(Tono.aviso);
      } else {
        _decir(Tono.ok, 'Cuenta cada llanta de ${textoPlaca('${l['nombre']}')}');
      }
    } catch (e) {
      if (mounted) _decir(Tono.error, explicar(e));
    }
  }

  Future<void> _llanta(String code) async {
    Map? art;
    final ya = _tally.buscar(code);
    if (ya != null) {
      art = {'clave': ya.clave};
    } else {
      try {
        art = (await Api.articuloPorCodigo(code))?.toLinea();
      } catch (e) {
        if (mounted) _decir(Tono.error, e is SinConexion ? 'Sin señal: no puedo reconocer esta llanta. Vuelve a escanearla con señal.' : explicar(e));
        return;
      }
      if (!mounted) return;
      if (art == null) {
        _decir(Tono.error, 'Código no reconocido: $code');
        final a = await noReconocido(context, code);
        if (a == null || !mounted) return;
        art = a.toLinea();
      }
    }
    _sumar(art, 1);
  }

  void _sumar(Map art, int n) {
    final l = _tally.sumar(art, n);
    setState(() => _ultima = l.clave);
    _decir(Tono.ok, '+$n  ${l.medida}  ·  llevas ${l.contado}');
  }

  /// Envía (o deja en cola) lo contado. Regresa false si no se pudo.
  Future<bool> _enviar({bool mostrarResultado = true}) async {
    final lote = _lote!;
    try {
      final r = await Api.enviar('/conteo', {'ubicacion': '${lote['codigo']}', 'lineas': _tally.paraEnviar()});
      if (!mounted) return true;
      final nombre = '${lote['nombre']}';
      setState(() {
        _lote = null;
        _tally = Tally();
        _ultima = null;
        _aviso = null;
      });
      if (r == null) {
        _decir(Tono.aviso, 'Sin señal: el conteo de ${textoPlaca(nombre)} se guardó y se enviará solo.');
      } else if (mostrarResultado) {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => ResultadoConteoScreen(nombre: nombre, r: r)));
      } else {
        final bien = r['tipo'] == 'arranque' || r['estado'] == 'cuadra';
        _decir(bien ? Tono.ok : Tono.aviso,
            '${textoPlaca(nombre)}: ${r['tipo'] == 'arranque' ? 'cargado' : r['estado'] == 'cuadra' ? 'cuadra' : 'queda por aprobar'}');
      }
      return true;
    } catch (e) {
      // 409: el lote se cerró mientras se contaba. Lo contado se queda en pantalla.
      if (mounted) _decir(Tono.error, e is ApiError && e.status == 409 ? e.mensaje : 'No se envió el conteo: ${explicar(e)}');
      return false;
    }
  }

  Future<void> _terminar() async {
    final total = _tally.total;
    final si = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('¿Terminar conteo?', style: cond(28)),
        content: Text(
            total == 0
                ? 'El lote ${textoPlaca('${_lote!['nombre']}')} queda registrado como vacío (0 piezas).'
                : 'Vas a registrar $total piezas en ${textoPlaca('${_lote!['nombre']}')}.',
            style: const TextStyle(fontSize: 17)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Seguir contando')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Terminar')),
        ],
      ),
    );
    if (si != true || !mounted) return;
    setState(() => _ocupado = true);
    await _enviar();
    if (mounted) setState(() => _ocupado = false);
  }

  Future<void> _salirConPendiente() async {
    final si = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('¿Salir sin terminar?', style: cond(28)),
        content: const Text('Se pierde lo que llevas contado en este lote.', style: TextStyle(fontSize: 17)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Salir y perderlo')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Seguir contando')),
        ],
      ),
    );
    if (si == true && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final lote = _lote;
    return PopScope(
      canPop: lote == null || _tally.vacio,
      onPopInvokedWithResult: (hecho, _) {
        if (!hecho) _salirConPendiente();
      },
      child: ScanScope(
        onScan: _onScan,
        child: Scaffold(
          appBar: AppBar(title: const Text('Levantamiento'), actions: [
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
          body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
            if (lote != null)
              _encabezado(lote)
            else if (_cerrado != null)
              _tarjetaCerrado(_cerrado!)
            else
              _inicio(),
            if (_ocupado) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator()),
            if (_aviso != null)
              Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: colorTono(_tono), borderRadius: BorderRadius.circular(radioTarjeta)),
                child: Text(_aviso!, style: cond(24, color: _tono == Tono.aviso ? tinta : Colors.white, height: 1.15)),
              ),
            if (lote != null) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 20, 4, 6),
                child: Row(children: [
                  Expanded(child: Text('Contado', style: cond(22))),
                  Text('${miles(_tally.total)} piezas', style: cond(22, color: azul)),
                ]),
              ),
              if (_tally.vacio)
                const Aviso(
                    icono: Icons.barcode_reader,
                    titulo: 'Escanea cada llanta',
                    detalle: 'Si el lote está vacío, termina el conteo así: también cuenta.'),
              for (final l in _tally.lineas) _linea(l),
            ],
          ]),
          bottomNavigationBar: lote == null
              ? null
              : BarraInferior(child: ElevatedButton.icon(
                      onPressed: _ocupado ? null : _terminar,
                      icon: const Icon(Icons.flag_rounded),
                      label: const Text('Terminar conteo'),
                    )),
        ),
      ),
    );
  }

  Widget _inicio() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(radioTarjeta), boxShadow: sombra),
          child: Column(children: [
            IconoCirculo(Icons.qr_code_2_rounded, fondo: azul.withValues(alpha: 0.1), color: azul, tam: 88),
            const SizedBox(height: 8),
            Text('Escanea la etiqueta del lote', textAlign: TextAlign.center, style: cond(30, height: 1.1)),
            const SizedBox(height: 4),
            const Text('Luego cada llanta que veas en él. Es ciego: no ves lo que dice el sistema.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: gris)),
          ]),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _ubics.isEmpty
              ? null
              : () async {
                  final u = await elegirUbicacion(context, _ubics);
                  if (u != null && mounted) await _abrirLote(u.codigo);
                },
          icon: const Icon(Icons.list_rounded),
          label: const Text('Elegir de la lista'),
        ),
      ]);

  Widget _encabezado(Map lote) {
    final reconteo = lote['modo'] == 'reconteo';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Placa(rotulo: reconteo ? 'CONTANDO' : 'LEVANTANDO', texto: textoPlaca('${lote['nombre']}')),
      const SizedBox(height: 8),
      if (reconteo)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: ambar, borderRadius: BorderRadius.circular(radioTarjeta)),
          child: Row(children: [
            const Icon(Icons.lock_open_rounded, color: tinta),
            const SizedBox(width: 8),
            Expanded(child: Text('Reconteo autorizado por el jefe', style: cond(20, height: 1.1))),
          ]),
        )
      else
        const Text('Primer conteo: lo que cuentes se carga como existencia del lote.',
            style: TextStyle(fontSize: 16, color: gris)),
    ]);
  }

  Widget _tarjetaCerrado(Map l) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Card(
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 20),
            child: Column(children: [
              IconoCirculo(Icons.lock_rounded, fondo: verde.withValues(alpha: 0.12), color: verde, tam: 88),
              const SizedBox(height: 12),
              Placa(texto: textoPlaca('${l['nombre']}'), chica: true),
              const SizedBox(height: 10),
              Text(l['levantamientoCerrado'] != null ? 'El levantamiento ya se cerró' : 'Este lote ya se levantó',
                  textAlign: TextAlign.center, style: cond(30, height: 1.1)),
              if (textoLevantado(l['levantado']).isNotEmpty)
                Text(textoLevantado(l['levantado']), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, color: gris)),
              const SizedBox(height: 10),
              Text(
                  l['levantamientoCerrado'] != null
                      ? 'En esta sucursal ya no se cuenta con la Zebra; el almacén virtual cambia con entradas, acomodos y salidas.'
                      : 'Si hay que contarlo otra vez, el jefe lo reabre en la plataforma.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16)),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () => setState(() => _cerrado = null),
          icon: const Icon(Icons.qr_code_scanner_rounded),
          label: const Text('Escanear otro lote'),
        ),
      ]);

  Widget _linea(LineaConteo l) {
    final resaltada = l.clave == _ultima;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: resaltada ? azul : linea, width: resaltada ? 3 : 1),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.medida.isEmpty ? l.clave : l.medida, style: cond(26, height: 1.1)),
              Text(l.desc, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15)),
              Text([l.marca, l.clave].where((x) => x.isNotEmpty).join('  ·  '), style: const TextStyle(fontSize: 14, color: gris)),
            ]),
          ),
          Text('${l.contado}', style: cond(44, color: azul, height: 1)),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => setState(() => _tally.quitar(l.clave)),
              icon: const Icon(Icons.remove_rounded),
              label: const Text('1'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () async {
                final n = await pedirCantidad(context,
                    titulo: '¿Cuántas más?', detalle: '${l.medida}  ·  ${l.clave}', confirmarArriba: 10, accion: 'Sumar');
                if (n != null && mounted) _sumar({'clave': l.clave}, n);
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Varias'),
            ),
          ),
        ]),
      ]),
    );
  }
}

class ResultadoConteoScreen extends StatelessWidget {
  final String nombre;
  final Map r;
  const ResultadoConteoScreen({super.key, required this.nombre, required this.r});

  @override
  Widget build(BuildContext context) {
    final lineas = (r['lineas'] as List? ?? []).whereType<Map>().toList();
    if (r['tipo'] == 'arranque') return _cargado(context, lineas);
    final cuadra = r['estado'] == 'cuadra';
    return Scaffold(
      appBar: AppBar(title: const Text('Conteo enviado'), automaticallyImplyLeading: false),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Placa(rotulo: 'LOTE', texto: textoPlaca(nombre)),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: cuadra ? verde : ambar, borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            Icon(cuadra ? Icons.check_circle_rounded : Icons.pending_actions_rounded, size: 72, color: cuadra ? Colors.white : tinta),
            Text(cuadra ? 'Cuadra' : 'Por aprobar', style: cond(40, color: cuadra ? Colors.white : tinta, height: 1.1)),
            if (!cuadra)
              const Text('Queda para que el jefe lo apruebe en la plataforma.',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 17, color: tinta, fontWeight: FontWeight.w600)),
          ]),
        ),
        if (lineas.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 20, 4, 6),
            child: Row(children: [
              Expanded(child: Text('Llanta', style: cond(18, color: gris))),
              SizedBox(width: 64, child: Text('Sistema', textAlign: TextAlign.end, style: cond(18, color: gris))),
              SizedBox(width: 64, child: Text('Contado', textAlign: TextAlign.end, style: cond(18, color: gris))),
              SizedBox(width: 56, child: Text('Dif.', textAlign: TextAlign.end, style: cond(18, color: gris))),
            ]),
          ),
          for (final l in lineas)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${l['medida'] ?? l['clave']}', style: cond(22, height: 1.1)),
                      Text('${l['desc'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: gris)),
                    ]),
                  ),
                  SizedBox(width: 64, child: Text('${_n(l['sistema'])}', textAlign: TextAlign.end, style: cond(24, color: gris))),
                  SizedBox(width: 64, child: Text('${_n(l['contado'])}', textAlign: TextAlign.end, style: cond(24))),
                  SizedBox(
                    width: 56,
                    child: Text(
                      _n(l['diferencia']) == 0 ? '0' : '${_n(l['diferencia']) > 0 ? '+' : ''}${_n(l['diferencia'])}',
                      textAlign: TextAlign.end,
                      style: cond(24, color: _n(l['diferencia']) == 0 ? verde : rojo),
                    ),
                  ),
                ]),
              ),
            ),
        ],
      ]),
      bottomNavigationBar: BarraInferior(child: ElevatedButton(onPressed: () => Navigator.pop(context), child: const Text('Listo'))),
    );
  }

  /// Levantamiento (primer conteo): se carga tal cual, no hay contra qué comparar.
  Widget _cargado(BuildContext context, List<Map> lineas) {
    final total = lineas.fold<int>(0, (s, l) => s + _n(l['contado']));
    return Scaffold(
      appBar: AppBar(title: const Text('Levantamiento enviado'), automaticallyImplyLeading: false),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Placa(rotulo: 'LOTE', texto: textoPlaca(nombre)),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: verde, borderRadius: BorderRadius.circular(radioTarjeta)),
          child: Column(children: [
            const Icon(Icons.check_circle_rounded, size: 72, color: Colors.white),
            Text('Lote cargado', style: cond(40, color: Colors.white, height: 1.1)),
            Text(total == 0 ? 'Quedó vacío (0 piezas)' : '${miles(total)} piezas ya son la existencia de este lote',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 17, color: Colors.white, fontWeight: FontWeight.w600)),
          ]),
        ),
        if (lineas.isNotEmpty)
          Grupo(margin: const EdgeInsets.only(top: 16), sangria: 16, children: [
            for (final l in lineas)
              ListTile(
                title: Text('${l['medida'] ?? l['clave']}', style: cond(22, height: 1.1)),
                subtitle: Text('${l['desc'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: Text('${_n(l['contado'])}', style: cond(30, color: azul)),
              ),
          ]),
      ]),
      bottomNavigationBar:
          BarraInferior(child: ElevatedButton(onPressed: () => Navigator.pop(context), child: const Text('Listo'))),
    );
  }
}
