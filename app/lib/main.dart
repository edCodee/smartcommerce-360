import 'package:flutter/material.dart';

import 'config.dart';
import 'vistas/clientes_vista.dart';
import 'vistas/clusters_vista.dart';
import 'vistas/dashboard_vista.dart';
import 'vistas/ranking_vista.dart';
import 'vistas/sucursales_vista.dart';

void main() {
  runApp(const SmartCommerceApp());
}

class SmartCommerceApp extends StatelessWidget {
  const SmartCommerceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SmartCommerce 360',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF0B6E4F), useMaterial3: true),
      home: const PantallaPrincipal(),
    );
  }
}

class _Seccion {
  const _Seccion(this.titulo, this.icono, this.iconoActivo);

  final String titulo;
  final IconData icono;
  final IconData iconoActivo;
}

const List<_Seccion> _secciones = [
  _Seccion('Indicadores', Icons.dashboard_outlined, Icons.dashboard),
  _Seccion('Productos', Icons.leaderboard_outlined, Icons.leaderboard),
  _Seccion('Sucursales', Icons.storefront_outlined, Icons.storefront),
  _Seccion('Clústeres', Icons.bubble_chart_outlined, Icons.bubble_chart),
  _Seccion('Clientes', Icons.people_outline, Icons.people),
];

class PantallaPrincipal extends StatefulWidget {
  const PantallaPrincipal({super.key});

  @override
  State<PantallaPrincipal> createState() => _PantallaPrincipalState();
}

class _PantallaPrincipalState extends State<PantallaPrincipal> {
  int _indice = 0;

  Widget _vista() {
    switch (_indice) {
      case 0:
        return const DashboardVista();
      case 1:
        return const RankingVista();
      case 2:
        return const SucursalesVista();
      case 3:
        return const ClustersVista();
      default:
        return const ClientesVista();
    }
  }

  @override
  Widget build(BuildContext context) {
    final amplio = MediaQuery.sizeOf(context).width >= 900;
    final contenido = _vista();
    return Scaffold(
      appBar: AppBar(
        title: Text('SmartCommerce 360 · ${_secciones[_indice].titulo}'),
        actions: [
          if (amplio)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(child: Text('API: ${Config.urlBase}', style: Theme.of(context).textTheme.bodySmall)),
            ),
        ],
      ),
      body: amplio
          ? Row(children: [
              NavigationRail(
                selectedIndex: _indice,
                onDestinationSelected: (i) => setState(() => _indice = i),
                labelType: NavigationRailLabelType.all,
                destinations: [
                  for (final s in _secciones) NavigationRailDestination(icon: Icon(s.icono), selectedIcon: Icon(s.iconoActivo), label: Text(s.titulo)),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: contenido),
            ])
          : contenido,
      bottomNavigationBar: amplio
          ? null
          : NavigationBar(
              selectedIndex: _indice,
              onDestinationSelected: (i) => setState(() => _indice = i),
              destinations: [
                for (final s in _secciones) NavigationDestination(icon: Icon(s.icono), selectedIcon: Icon(s.iconoActivo), label: s.titulo),
              ],
            ),
    );
  }
}
