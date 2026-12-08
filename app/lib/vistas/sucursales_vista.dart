import 'package:flutter/material.dart';

import '../api/servicios.dart';
import '../modelos/modelos.dart';
import '../widgets/estado.dart';
import '../widgets/formato.dart';
import '../widgets/graficos.dart';

/// Rendimiento comercial por sucursal (GET /sucursales).
class SucursalesVista extends StatefulWidget {
  const SucursalesVista({super.key});

  @override
  State<SucursalesVista> createState() => _SucursalesVistaState();
}

class _SucursalesVistaState extends State<SucursalesVista> {
  late Future<List<SucursalRendimiento>> _futuro;

  @override
  void initState() {
    super.initState();
    _futuro = obtenerSucursales();
  }

  void _recargar() {
    if (!mounted) return;
    setState(() {
      _futuro = obtenerSucursales();
    });
  }

  @override
  Widget build(BuildContext context) {
    return VistaAsincrona<List<SucursalRendimiento>>(
      futuro: _futuro,
      onReintentar: _recargar,
      estaVacio: (lista) => lista.isEmpty,
      mensajeVacio: 'No hay sucursales con ventas.',
      constructor: (context, lista) {
        final texto = Theme.of(context).textTheme;
        final maximo = lista.fold<double>(0, (a, s) => s.ingresosNetos > a ? s.ingresosNetos : a);
        return ListView(padding: const EdgeInsets.all(16), children: [
          for (final s in lista)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    CircleAvatar(child: Text('#${s.posicion}')),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.sucursal, style: texto.titleMedium),
                        Text('${s.ciudad} · ${s.idSucursal}', style: texto.bodySmall),
                      ]),
                    ),
                    Text(moneda(s.ingresosNetos), style: texto.titleMedium),
                  ]),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    DatoEtiquetado('Margen comercial', moneda(s.margenComercial)),
                    DatoEtiquetado('Margen %', porcentaje(s.margenPct)),
                    DatoEtiquetado('Ventas', entero(s.ventas)),
                    DatoEtiquetado('Unidades', entero(s.unidades)),
                    DatoEtiquetado('Clientes', entero(s.clientes)),
                    DatoEtiquetado('Ticket promedio', moneda(s.ticketPromedio)),
                  ]),
                  const SizedBox(height: 8),
                  BarraHorizontal(etiqueta: 'Participación en ingresos', valor: s.ingresosNetos, maximo: maximo, texto: porcentaje(s.participacionPct)),
                ]),
              ),
            ),
        ]);
      },
    );
  }
}
