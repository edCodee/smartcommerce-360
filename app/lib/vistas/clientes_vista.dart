import 'package:flutter/material.dart';

import '../api/servicios.dart';
import '../modelos/modelos.dart';
import '../widgets/estado.dart';
import '../widgets/formato.dart';
import '../widgets/graficos.dart';

/// Consulta de clientes segmentados (GET /segmentacion), con búsqueda, filtro por clúster y paginación.
class ClientesVista extends StatefulWidget {
  const ClientesVista({super.key});

  @override
  State<ClientesVista> createState() => _ClientesVistaState();
}

class _ClientesVistaState extends State<ClientesVista> {
  final TextEditingController _buscar = TextEditingController();
  static const int _tamano = 20;
  int? _cluster;
  int _pagina = 1;
  List<OpcionCatalogo>? _clusters;
  late Future<PaginaClientes> _futuro;

  @override
  void initState() {
    super.initState();
    _futuro = _cargar();
  }

  @override
  void dispose() {
    _buscar.dispose();
    super.dispose();
  }

  Future<PaginaClientes> _cargar() async {
    _clusters ??= (await obtenerCatalogos()).clusters;
    return obtenerClientes(cluster: _cluster, buscar: _buscar.text.trim(), pagina: _pagina, tamano: _tamano);
  }

  void _recargar({bool reiniciarPagina = false}) {
    if (!mounted) return;
    if (reiniciarPagina) _pagina = 1;
    setState(() {
      _futuro = _cargar();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: TextField(
          controller: _buscar,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'Buscar cliente por nombre o código',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              icon: const Icon(Icons.clear),
              tooltip: 'Limpiar búsqueda',
              onPressed: () {
                _buscar.clear();
                _recargar(reiniciarPagina: true);
              },
            ),
          ),
          onSubmitted: (_) => _recargar(reiniciarPagina: true),
        ),
      ),
      Expanded(
        child: VistaAsincrona<PaginaClientes>(
          futuro: _futuro,
          onReintentar: _recargar,
          constructor: (context, pagina) => Column(children: [
            _chips(),
            Expanded(
              child: pagina.clientes.isEmpty
                  ? const VistaVacia(mensaje: 'No hay clientes para la búsqueda o el clúster seleccionado.')
                  : ListView.separated(
                      itemCount: pagina.clientes.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) => _fila(context, pagina.clientes[i]),
                    ),
            ),
            _paginacion(pagina),
          ]),
        ),
      ),
    ]);
  }

  Widget _chips() {
    final opciones = _clusters ?? const <OpcionCatalogo>[];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Wrap(spacing: 8, runSpacing: 4, children: [
        ChoiceChip(
          label: const Text('Todos'),
          selected: _cluster == null,
          onSelected: (_) {
            _cluster = null;
            _recargar(reiniciarPagina: true);
          },
        ),
        for (final o in opciones)
          ChoiceChip(
            avatar: CircleAvatar(backgroundColor: colorCluster(int.tryParse(o.id) ?? 0), radius: 6),
            label: Text('${o.id}. ${o.nombre}'),
            selected: _cluster == int.tryParse(o.id),
            onSelected: (_) {
              _cluster = int.tryParse(o.id);
              _recargar(reiniciarPagina: true);
            },
          ),
      ]),
    );
  }

  Widget _fila(BuildContext context, ClienteSegmentado c) {
    final texto = Theme.of(context).textTheme;
    return ListTile(
      leading: CircleAvatar(backgroundColor: colorCluster(c.cluster), foregroundColor: Colors.white, child: Text('${c.cluster}')),
      title: Text('${c.cliente} · ${c.idCliente}'),
      subtitle: Text('${c.segmento} · ${c.ciudad} · ${c.edad} años'),
      trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(moneda(c.gastoTotal), style: texto.titleSmall),
        Text('${c.frecuencia} compras', style: texto.bodySmall),
      ]),
      onTap: () => _detalle(c),
    );
  }

  Widget _paginacion(PaginaClientes p) {
    final paginas = p.paginas == 0 ? 1 : p.paginas;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton(
          icon: const Icon(Icons.chevron_left),
          tooltip: 'Página anterior',
          onPressed: _pagina > 1
              ? () {
                  _pagina--;
                  _recargar();
                }
              : null,
        ),
        Text('Página ${p.pagina} de $paginas · ${entero(p.total)} clientes'),
        IconButton(
          icon: const Icon(Icons.chevron_right),
          tooltip: 'Página siguiente',
          onPressed: _pagina < paginas
              ? () {
                  _pagina++;
                  _recargar();
                }
              : null,
        ),
      ]),
    );
  }

  void _detalle(ClienteSegmentado c) {
    Widget fila(String etiqueta, String valor) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            SizedBox(width: 170, child: Text(etiqueta, style: Theme.of(context).textTheme.bodySmall)),
            Expanded(child: Text(valor)),
          ]),
        );
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CircleAvatar(backgroundColor: colorCluster(c.cluster), foregroundColor: Colors.white, child: Text('${c.cluster}')),
              const SizedBox(width: 12),
              Expanded(child: Text(c.cliente, style: Theme.of(context).textTheme.titleLarge)),
            ]),
            const Divider(),
            fila('Código', c.idCliente),
            fila('Ciudad', c.ciudad),
            fila('Edad', '${c.edad} años'),
            fila('Gasto total', moneda(c.gastoTotal)),
            fila('Frecuencia de compra', '${c.frecuencia} ventas'),
            fila('Ticket promedio', moneda(c.ticketPromedio)),
            fila('Clúster', '${c.cluster} · ${c.segmento}'),
            fila('Distancia al centro', decimal(c.distanciaCentro, 4)),
          ]),
        ),
      ),
    );
  }
}
