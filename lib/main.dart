import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'screens/shell.dart';
import 'screens/login.dart';
import 'theme.dart';
import 'zebra_channel_manager.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ZebraChannelManager.initialize();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(estiloBarras);
  await Api.init();
  Api.onSesionVencida = () => navigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen(mensaje: 'Tu sesión venció. Entra de nuevo.')),
        (_) => false,
      );
  runApp(const WmsApp());
}

class WmsApp extends StatefulWidget {
  const WmsApp({super.key});
  @override
  State<WmsApp> createState() => _WmsAppState();
}

class _WmsAppState extends State<WmsApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) Api.enviarCola();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'WMS Nieto',
        debugShowCheckedModeBanner: false,
        navigatorKey: navigatorKey,
        scaffoldMessengerKey: messengerKey,
        theme: buildTheme(),
        home: Api.servidor.isEmpty
            ? const AjustesScreen(primeraVez: true)
            : Api.token == null
                ? const LoginScreen()
                : const Shell(),
      );
}
