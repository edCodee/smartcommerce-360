import 'package:flutter/material.dart';

import '../api/servicios.dart';
import '../modelos/modelos.dart';
import '../widgets/estado.dart';
import '../widgets/formato.dart';
import '../widgets/graficos.dart';

/// Dashboard de indicadores comerciales (GET /catalogos, /indicadores, /indicadores/mensual).
class DashboardVista extends StatefulWidget {
  const DashboardVista({super.key});

  @override
  State<DashboardVista> createState() => _DashboardVistaState();
}

class _DatosDashboard {
  const _DatosDashboard(this.indicadores, this.mensual);

  final Indicadores indicadores;
  final List<IndicadorMensual> mensual;
}

class _DashboardVistaState extends State<DashboardVista> {
  late Future<_DatosDashboard> _futuro;
  Catalogos? _catalogos;
  String? _sucursal;
  String? _categoria;
  DateTimeRange? _rango;

  @override
  void initState() {
    super.initState();
    _futuro = _cargar();
  }

  Filtros get _filtros => Filtros(fechaInicio: _rango?.start, fechaFin: _rango?.end, idSucursal: _sucursal, idCategoria: _categoria);

  Future<_DatosDashboard> _cargar() async {
    _catalogos ??= await obtenerCatalogos();
    final filtros = _filtros;
    final indicadores = await obtenerIndicadores(filtros);
    final mensual = await obtenerMensual(filtros);
    return _DatosDashboard(indicadores, mensual);
  }

  void _recargar() {
    if (!mounted) return;
    setState(() {
      _futuro = _cargar();
    });
  }

  Future<void> _elegirRango() async {
    final c = _catalogos;
    final rango = await showDateRangePicker(
      context: context,
      firstDate: c?.fechaDesde ?? DateTime(2025, 1, 1),
      lastDate: c?.fechaHasta ?? DateTime(2027, 12, 31),
      initialDateRange: _rango,
      helpText: 'Rango de fechas',
    );
    if (rango == null || !mounted) return;
    _rango = rango;
    _recargar();
  }

  void _limpiar() {
    _sucursal = null;
    _categoria = null;
    _rango = null;
    _recargar();
  }

  String _etiquetaMes(String mes) {
    final partes = mes.split(' ');
    return partes.length == 2 && partes[1].length == 4 ? '${partes[0]} ${partes[1].substring(2)}' : mes;
  }

  @override
  Widget build(BuildContext context) {
    return VistaAsincrona<_DatosDashboard>(
      futuro: _futuro,
      onReintentar: _recargar,
      constructor: (context, datos) {
        final i = datos.indicadores;
        final esquema = Theme.of(context).colorScheme;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _barraFiltros(),
            const SizedBox(height: 16),
            if (i.vacio)
              const SizedBox(height: 320, child: VistaVacia(mensaje: 'No hay ventas para los filtros seleccionados.'))
            else ...[
              Wrap(spacing: 12, runSpacing: 12, children: [
                TarjetaIndicador(titulo: 'Ingresos netos', valor: moneda(i.ingresosNetos), icono: Icons.attach_money, color: esquema.primary),
                TarjetaIndicador(titulo: 'Unidades vendidas', valor: entero(i.unidadesVendidas), icono: Icons.inventory_2_outlined, color: esquema.secondary),
                TarjetaIndicador(titulo: 'Clientes con compras', valor: entero(i.clientesConCompras), icono: Icons.people_outline, color: esquema.tertiary),
                TarjetaIndicador(titulo: 'Margen comercial', valor: moneda(i.margenComercial), icono: Icons.trending_up, color: esquema.primary),
                TarjetaIndicador(titulo: 'Cantidad de ventas', valor: entero(i.cantidadVentas), icono: Icons.receipt_long_outlined, color: esquema.secondary),
                TarjetaIndicador(titulo: 'Margen %', valor: porcentaje(i.margenPct), icono: Icons.percent, color: esquema.tertiary),
                TarjetaIndicador(titulo: 'Ticket promedio', valor: moneda(i.ticketPromedio), icono: Icons.shopping_cart_outlined, color: esquema.primary),
              ]),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Evolución mensual de ventas', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 12),
                    if (datos.mensual.isEmpty)
                      const SizedBox(height: 200, child: VistaVacia(mensaje: 'Sin datos mensuales.'))
                    else
                      GraficoLineas(
                        etiquetas: [for (final m in datos.mensual) _etiquetaMes(m.mes)],
                        series: [
                          SerieGrafico('Ingresos netos', [for (final m in datos.mensual) m.ingresosNetos], esquema.primary),
                          SerieGrafico('Margen comercial', [for (final m in datos.mensual) m.margenComercial], esquema.tertiary),
                        ],
                      ),
                  ]),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _barraFiltros() {
    final c = _catalogos;
    if (c == null) return const SizedBox.shrink();
    final rangoTexto = _rango == null ? 'Todo el periodo' : '${fechaCorta(_rango!.start)} - ${fechaCorta(_rango!.end)}';
    return Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
      DropdownButton<String?>(
        value: _sucursal,
        hint: const Text('Todas las sucursales'),
        items: [
          const DropdownMenuItem<String?>(value: null, child: Text('Todas las sucursales')),
          for (final s in c.sucursales) DropdownMenuItem<String?>(value: s.id, child: Text(s.nombre)),
        ],
        onChanged: (v) {
          _sucursal = v;
          _recargar();
        },
      ),
      DropdownButton<String?>(
        value: _categoria,
        hint: const Text('Todas las categorías'),
        items: [
          const DropdownMenuItem<String?>(value: null, child: Text('Todas las categorías')),
          for (final s in c.categorias) DropdownMenuItem<String?>(value: s.id, child: Text(s.nombre)),
        ],
        onChanged: (v) {
          _categoria = v;
          _recargar();
        },
      ),
      OutlinedButton.icon(onPressed: _elegirRango, icon: const Icon(Icons.date_range), label: Text(rangoTexto)),
      if (_sucursal != null || _categoria != null || _rango != null)
        TextButton.icon(onPressed: _limpiar, icon: const Icon(Icons.filter_alt_off), label: const Text('Limpiar filtros')),
    ]);
  }
}
