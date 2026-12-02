import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'consultar.dart';
import 'inicio.dart';
import 'lista_documentos.dart';
import 'login.dart';

/// Pestañas principales. Los procesos (cotejar, acomodar, contar…) se abren encima, sin barra inferior.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _i = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: IndexedStack(index: _i, children: [
          const InicioScreen(),
          const DocumentosScreen(tipo: 'entrada', movimientos: true),
          ConsultarScreen(activa: _i == 2),
          const CuentaScreen(),
        ]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _i,
          onDestinationSelected: (i) => setState(() => _i = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Inicio'),
            NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long_rounded), label: 'Movimientos'),
            NavigationDestination(icon: Icon(Icons.search_rounded), label: 'Consultar'),
            NavigationDestination(
                icon: Icon(Icons.account_circle_outlined), selectedIcon: Icon(Icons.account_circle_rounded), label: 'Cuenta'),
          ],
        ),
      );
}

class CuentaScreen extends StatelessWidget {
  const CuentaScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final u = Api.usuario;
    final nombre = u?.nombre ?? '';
    final iniciales = nombre.split(' ').where((p) => p.isNotEmpty).take(2).map((p) => p[0].toUpperCase()).join();
    Widget fila(IconData i, String t, String d, {VoidCallback? onTap, Widget? trailing}) => ListTile(
          leading: IconoCirculo(i, fondo: azul.withValues(alpha: 0.1), color: azul),
          title: Text(t),
          subtitle: Text(d, style: const TextStyle(fontSize: 15)),
          trailing: trailing ?? (onTap == null ? null : const Icon(Icons.chevron_right_rounded, color: gris)),
          onTap: onTap,
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Cuenta'), actions: const [PendientesChip()]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: azul,
                child: Text(iniciales.isEmpty ? '?' : iniciales, style: cond(26, color: Colors.white)),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(nombre, style: cond(26, height: 1.1)),
                  Text(u?.usuario ?? '', style: const TextStyle(fontSize: 15, color: gris)),
                  const SizedBox(height: 6),
                  Pill(u?.sucursal ?? ''),
                ]),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Grupo(children: [
          fila(Icons.store_rounded, 'Sucursal', u?.sucursalNombre ?? ''),
          fila(Icons.dns_rounded, 'Conexión', Api.servidor,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AjustesScreen()))),
          ValueListenableBuilder<int>(
            valueListenable: Api.pendientes,
            builder: (_, n, _) => fila(
              Icons.cloud_upload_rounded,
              'Por enviar',
              n == 0 ? 'Todo enviado' : '$n escaneos guardados sin señal',
              onTap: n == 0 ? null : Api.enviarCola,
              trailing: n == 0 ? const Icon(Icons.check_circle_rounded, color: verde) : Pill('$n'),
            ),
          ),
        ]),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          style: tonal(rojo),
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Salir'),
          onPressed: () async {
            await Api.salir();
            if (!context.mounted) return;
            Navigator.of(context, rootNavigator: true)
                .pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
          },
        ),
      ]),
    );
  }
}
