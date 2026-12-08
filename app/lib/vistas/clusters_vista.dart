import 'package:flutter/material.dart';

import '../api/servicios.dart';
import '../modelos/modelos.dart';
import '../widgets/estado.dart';
import '../widgets/formato.dart';
import '../widgets/graficos.dart';

/// Resumen de clústeres del modelo K-Means vigente (GET /clusters).
class ClustersVista extends StatefulWidget {
  const ClustersVista({super.key});

  @override
  State<ClustersVista> createState() => _ClustersVistaState();
}

class _ClustersVistaState extends State<ClustersVista> {
  late Future<ResumenClusters> _futuro;

  @override
  void initState() {
    super.initState();
    _futuro = obtenerClusters();
  }

  void _recargar() {
    if (!mounted) return;
    setState(() {
      _futuro = obtenerClusters();
    });
  }

  @override
  Widget build(BuildContext context) {
    return VistaAsincrona<ResumenClusters>(
      futuro: _futuro,
      onReintentar: _recargar,
      estaVacio: (r) => r.clusters.isEmpty,
      mensajeVacio: 'No hay clústeres en el modelo vigente.',
      constructor: (context, r) {
        final m = r.modelo;
        return ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.hub_outlined),
              title: Text('Modelo K-Means #${m.idModelo} · k = ${m.k}'),
              subtitle: Text('${entero(m.nClientes)} clientes · variables: ${m.variables} · semilla ${m.semilla} · Silhouette ${decimal(m.silhouette, 4)}'),
            ),
          ),
          const SizedBox(height: 8),
          for (final c in r.clusters) _tarjeta(context, c),
        ]);
      },
    );
  }

  Widget _tarjeta(BuildContext context, ClusterResumen c) {
    final color = colorCluster(c.cluster);
    final texto = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(backgroundColor: color, foregroundColor: Colors.white, child: Text('${c.cluster}')),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.segmento, style: texto.titleMedium),
                Text('${entero(c.clientes)} clientes (${porcentaje(c.porcentajeClientes)})', style: texto.bodySmall),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            DatoEtiquetado('Gasto promedio', moneda(c.gastoPromedio)),
            DatoEtiquetado('Frecuencia promedio', '${decimal(c.frecuenciaPromedio, 1)} compras'),
            DatoEtiquetado('Edad promedio', '${decimal(c.edadPromedio, 1)} años'),
            DatoEtiquetado('Ticket promedio', moneda(c.ticketPromedio)),
            DatoEtiquetado('Categoría principal', c.categoriaPrincipal),
          ]),
          const SizedBox(height: 8),
          BarraHorizontal(etiqueta: 'Participación en ingresos', valor: c.porcentajeIngresos, maximo: 100, texto: porcentaje(c.porcentajeIngresos), color: color),
          const SizedBox(height: 8),
          Text(c.interpretacion, style: texto.bodyMedium),
          const SizedBox(height: 6),
          Text('Uso comercial: ${c.recomendacion}', style: texto.bodyMedium?.copyWith(fontStyle: FontStyle.italic)),
        ]),
      ),
    );
  }
}
