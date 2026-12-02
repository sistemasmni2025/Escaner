import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'models.dart';

/// El servidor contestó con error (4xx/5xx). [mensaje] ya viene en español listo para el operador.
class ApiError implements Exception {
  final int status;
  final String mensaje;
  final dynamic data; // cuerpo completo (p. ej. { error, faltan } al terminar)
  ApiError(this.status, this.mensaje, [this.data]);
  @override
  String toString() => mensaje;
}

/// No hubo respuesta (sin red, servidor apagado, tiempo agotado).
class SinConexion implements Exception {
  @override
  String toString() => 'Sin conexión';
}

final navigatorKey = GlobalKey<NavigatorState>();
final messengerKey = GlobalKey<ScaffoldMessengerState>();

class Api {
  Api._();
  static late SharedPreferences _prefs;
  static String servidor = '';
  static String? token;
  static Usuario? usuario;

  /// Movimientos por enviar (cola sin conexión).
  static final pendientes = ValueNotifier<int>(0);
  static List<Map<String, dynamic>> _cola = [];
  static bool _enviando = false;
  static Timer? _timer;

  /// Se llama cuando el servidor responde 401: la app regresa al login.
  static VoidCallback? onSesionVencida;

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    servidor = _prefs.getString('servidor') ?? '';
    token = _prefs.getString('token');
    final u = _prefs.getString('usuario');
    usuario = u == null ? null : Usuario(jsonDecode(u));
    _cola = (jsonDecode(_prefs.getString('cola') ?? '[]') as List).cast<Map<String, dynamic>>();
    pendientes.value = _cola.length;
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => enviarCola());
  }

  static void dispose() => _timer?.cancel();

  /// Acepta "192.168.1.5:4200", "http://192.168.1.5:4200/" o con "/wms/api" al final.
  static String normalizarServidor(String s) {
    var t = s.trim().replaceAll(RegExp(r'/+$'), '');
    if (t.endsWith('/wms/api')) t = t.substring(0, t.length - 8);
    if (t.isNotEmpty && !t.contains('://')) t = 'http://$t';
    return t;
  }

  static Future<void> guardarServidor(String s) async {
    servidor = normalizarServidor(s);
    await _prefs.setString('servidor', servidor);
  }

  static Future<dynamic> _req(String metodo, String ruta, {Object? body, bool auth = true, String? base}) async {
    final uri = Uri.parse('${base ?? servidor}/wms/api$ruta');
    final headers = {
      'Content-Type': 'application/json',
      if (auth && token != null) 'Authorization': 'Bearer $token',
    };
    http.Response r;
    try {
      final f = metodo == 'GET'
          ? http.get(uri, headers: headers)
          : http.post(uri, headers: headers, body: jsonEncode(body ?? {}));
      r = await f.timeout(const Duration(seconds: 8));
    } on TimeoutException {
      throw SinConexion();
    } on http.ClientException {
      throw SinConexion();
    } on FormatException {
      throw ApiError(0, 'Dirección no válida');
    }
    dynamic data;
    try {
      data = r.body.isEmpty ? null : jsonDecode(utf8.decode(r.bodyBytes));
    } catch (_) {
      data = null;
    }
    if (r.statusCode >= 200 && r.statusCode < 300) return data;
    final msg = data is Map && data['error'] != null ? '${data['error']}' : 'No se pudo completar (${r.statusCode})';
    if (r.statusCode == 401 && auth) {
      await salir();
      onSesionVencida?.call();
    }
    throw ApiError(r.statusCode, msg, data);
  }

  static Future<dynamic> get(String ruta) => _req('GET', ruta);
  static Future<dynamic> post(String ruta, [Object? body]) => _req('POST', ruta, body: body);

  // ---- Sesión ----

  static Future<List<Map>> sucursales({String? base}) async =>
      ((await _req('GET', '/sucursales', auth: false, base: base)) as List).cast<Map>();

  static Future<void> login(String sucursal, String usuarioTxt, String pin) async {
    final r = await _req('POST', '/auth/login',
        body: {'sucursal': sucursal, 'usuario': usuarioTxt, 'pin': pin}, auth: false) as Map;
    token = '${r['token']}';
    usuario = Usuario(r['usuario'] as Map);
    await _prefs.setString('token', token!);
    await _prefs.setString('usuario', jsonEncode(usuario!.toJson()));
    await _prefs.setString('ultimaSucursal', sucursal);
    enviarCola();
  }

  static String? get ultimaSucursal => _prefs.getString('ultimaSucursal');

  static Future<void> salir() async {
    token = null;
    usuario = null;
    await _prefs.remove('token');
    await _prefs.remove('usuario');
  }

  // ---- Ubicaciones (con copia local por sucursal para trabajar sin red) ----

  static Future<List<Ubicacion>> ubicaciones() async {
    final key = 'ubic_${usuario?.sucursal}';
    try {
      final l = (await get('/ubicaciones') as List).cast<Map>();
      await _prefs.setString(key, jsonEncode(l));
      return l.map(Ubicacion.new).toList();
    } on SinConexion {
      final c = _prefs.getString(key);
      if (c == null) rethrow;
      return (jsonDecode(c) as List).cast<Map>().map(Ubicacion.new).toList();
    }
  }

  /// Código escaneado → artículo (vinculados, clave, MSPN). null si el servidor no lo reconoce (404).
  static Future<Articulo?> articuloPorCodigo(String codigo) async {
    try {
      final r = await get('/articulos/codigo/${Uri.encodeComponent(codigo)}') as Map;
      return Articulo(r['articulo'] as Map);
    } on ApiError catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  static Future<List<Articulo>> buscar(String q) async =>
      ((await get('/articulos/buscar?q=${Uri.encodeQueryComponent(q)}')) as List).cast<Map>().map(Articulo.new).toList();

  // ---- Envíos idempotentes (escaneo, quitar, dañada, acomodo) y cola sin señal ----

  /// POST con uuid. Regresa la respuesta, o null si quedó en la cola por falta de red.
  /// Lanza [ApiError] si el servidor lo rechaza (4xx).
  static Future<Map?> enviar(String ruta, Map<String, dynamic> body) async {
    body['uuid'] ??= const Uuid().v4();
    final item = <String, dynamic>{'ruta': ruta, 'body': body};
    // Si ya hay cola, este va detrás para respetar el orden.
    if (_cola.isNotEmpty) {
      await _encolar(item);
      enviarCola();
      return null;
    }
    try {
      return await post(ruta, body) as Map?;
    } on SinConexion {
      await _encolar(item);
      return null;
    } on ApiError catch (e) {
      if (e.status >= 500) {
        await _encolar(item);
        return null;
      }
      rethrow;
    }
  }

  static Future<void> _encolar(Map<String, dynamic> mov) async {
    _cola.add(mov);
    await _guardarCola();
  }

  static Future<void> _guardarCola() async {
    await _prefs.setString('cola', jsonEncode(_cola));
    pendientes.value = _cola.length;
  }

  static void _avisoCola(String t) => messengerKey.currentState?.showSnackBar(SnackBar(
        backgroundColor: const Color(0xFFE32323),
        duration: const Duration(seconds: 8),
        content: Text(t),
      ));

  /// Reintenta en orden. El servidor ignora uuid repetidos, así que reenviar es seguro.
  static Future<void> enviarCola() async {
    if (_enviando || _cola.isEmpty || token == null) return;
    _enviando = true;
    try {
      while (_cola.isNotEmpty) {
        final item = _cola.first;
        final ruta = item['ruta'], body = item['body'];
        // Elementos de la versión anterior (POST /movimientos ya no existe) se descartan.
        if (ruta is String && body is Map) {
          final que = body['codigo'] ?? body['clave'] ?? '';
          try {
            final r = await post(ruta, body);
            // Un escaneo guardado sin señal que resultó no válido no se registró: se avisa.
            if (r is Map && r['resultado'] != null && r['resultado'] != 'ok' && r['resultado'] != 'sobra') {
              _avisoCola('No se registró $que: ${r['mensaje'] ?? r['resultado']}');
            }
          } on SinConexion {
            return;
          } on ApiError catch (e) {
            if (e.status >= 500 || e.status == 401) return;
            _avisoCola('No se registró $que: ${e.mensaje}');
          }
        }
        _cola.removeAt(0);
        await _guardarCola();
      }
    } finally {
      _enviando = false;
    }
  }
}
