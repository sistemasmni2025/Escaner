import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'shell.dart';

class AjustesScreen extends StatefulWidget {
  final bool primeraVez;
  const AjustesScreen({super.key, this.primeraVez = false});
  @override
  State<AjustesScreen> createState() => _AjustesScreenState();
}

class _AjustesScreenState extends State<AjustesScreen> {
  late final _ctrl = TextEditingController(text: Api.servidor.isEmpty ? 'http://192.168.1.X:4200' : Api.servidor);
  String? _resultado;
  bool _ok = false, _probando = false;

  Future<void> _probar() async {
    setState(() {
      _probando = true;
      _resultado = null;
    });
    try {
      final l = await Api.sucursales(base: Api.normalizarServidor(_ctrl.text));
      _ok = true;
      _resultado = 'Conectado. ${l.length} sucursales.';
    } catch (e) {
      _ok = false;
      _resultado = 'No conecta: $e';
    }
    if (mounted) setState(() => _probando = false);
  }

  Future<void> _guardar() async {
    await Api.guardarServidor(_ctrl.text);
    if (!mounted) return;
    if (widget.primeraVez) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
    } else {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Ajustes de conexión')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          Text('Dirección de conexión', style: cond(22)),
          const SizedBox(height: 8),
          TextField(
            controller: _ctrl,
            keyboardType: TextInputType.url,
            style: const TextStyle(fontSize: 20),
          ),
          const SizedBox(height: 4),
          const Text('Ejemplo: http://192.168.1.20:4200', style: TextStyle(color: gris)),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: _probando ? null : _probar,
            icon: const Icon(Icons.wifi_tethering_rounded),
            label: Text(_probando ? 'Probando…' : 'Probar conexión'),
          ),
          if (_resultado != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(_resultado!,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: _ok ? verde : rojo)),
            ),
          const SizedBox(height: 12),
          ElevatedButton(onPressed: _guardar, child: const Text('Guardar')),
        ]),
      );
}

class LoginScreen extends StatefulWidget {
  final String? mensaje;
  const LoginScreen({super.key, this.mensaje});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  List<Map>? _sucursales;
  String? _sucursal, _error;
  final _usuario = TextEditingController();
  String _pin = '';
  bool _entrando = false;

  @override
  void initState() {
    super.initState();
    _error = widget.mensaje;
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _sucursales = null);
    try {
      final l = await Api.sucursales();
      final ultima = Api.ultimaSucursal;
      setState(() {
        _sucursales = l;
        _sucursal = l.any((s) => '${s['clave']}' == ultima)
            ? ultima
            : l.isEmpty
                ? null
                : '${l.first['clave']}';
      });
    } catch (e) {
      setState(() {
        _sucursales = [];
        _error = 'No pude traer las sucursales: $e';
      });
    }
  }

  void _digito(String d) {
    FocusScope.of(context).unfocus();
    if (_pin.length >= 4 || _entrando) return;
    setState(() => _pin += d);
    if (_pin.length == 4) _entrar();
  }

  Future<void> _entrar() async {
    if (_sucursal == null || _usuario.text.trim().isEmpty) {
      setState(() {
        _error = 'Elige sucursal y escribe tu usuario';
        _pin = '';
      });
      zumbidoError();
      return;
    }
    setState(() {
      _entrando = true;
      _error = null;
    });
    try {
      await Api.login(_sucursal!, _usuario.text.trim(), _pin);
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const Shell()), (_) => false);
    } catch (e) {
      zumbidoError();
      setState(() {
        _error = e is ApiError && e.status == 401 && e.mensaje.startsWith('Error del') ? 'Usuario o PIN incorrecto' : '$e';
        _pin = '';
        _entrando = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('WMS Nieto'), actions: [
          IconButton(
            icon: const Icon(Icons.settings_rounded),
            tooltip: 'Ajustes de conexión',
            onPressed: () async {
              final cambio = await Navigator.push<bool>(
                  context, MaterialPageRoute(builder: (_) => const AjustesScreen()));
              if (cambio == true) _cargar();
            },
          ),
        ]),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 20), children: [
          const Align(alignment: Alignment.centerLeft, child: Placa(rotulo: 'MULTILLANTAS NIETO', texto: 'ENTRA A TRABAJAR')),
          const SizedBox(height: 16),
          if (_sucursales == null)
            const LinearProgressIndicator()
          else if (_sucursales!.isEmpty)
            OutlinedButton(onPressed: _cargar, child: const Text('Reintentar'))
          else
            DropdownButtonFormField<String>(
              initialValue: _sucursal,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Sucursal'),
              style: Theme.of(context).textTheme.bodyLarge!.copyWith(fontSize: 20),
              items: [
                for (final s in _sucursales!)
                  DropdownMenuItem(value: '${s['clave']}', child: Text('${s['nombre']}')),
              ],
              onChanged: (v) => setState(() => _sucursal = v),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _usuario,
            style: const TextStyle(fontSize: 20),
            textCapitalization: TextCapitalization.none,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Usuario'),
          ),
          const SizedBox(height: 16),
          Text('PIN', textAlign: TextAlign.center, style: cond(22)),
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < 4; i++)
              Container(
                margin: const EdgeInsets.all(6),
                width: 44,
                height: 52,
                decoration: BoxDecoration(
                  color: i < _pin.length ? tinta : Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: tinta, width: 2),
                ),
                child: i < _pin.length ? const Icon(Icons.circle, color: amarillo, size: 16) : null,
              ),
          ]),
          if (_entrando) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: rojo, fontSize: 17, fontWeight: FontWeight.w600)),
            ),
          const SizedBox(height: 8),
          Keypad(
            onDigit: _digito,
            onBorrar: () => setState(() => _pin = _pin.isEmpty ? '' : _pin.substring(0, _pin.length - 1)),
          ),
        ]),
      );
}
