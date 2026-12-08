import 'package:flutter/material.dart';

import '../api/servicios.dart';
import '../modelos/modelos.dart';
import '../widgets/estado.dart';
import '../widgets/formato.dart';
import '../widgets/graficos.dart';

/// Ranking de productos (GET /productos/ranking).
class RankingVista extends StatefulWidget {
  const RankingVista({super.key});

  @override
  State<RankingVista> createState() => _RankingVistaState();
}

class _RankingVistaState extends State<RankingVista> {
  String _criterio = 'INGRESOS';
  int _top = 10;
  late Future<List<ProductoRanking>> _futuro;

  @override
  void initState() {
    super.initState();
    _futuro = obtenerRanking(_criterio, _top);
  }

  void _recargar() {
    if (!mounted) return;
    setState(() {
      _futuro = obtenerRanking(_criterio, _top);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'INGRESOS', label: Text('Ingresos'), icon: Icon(Icons.attach_money)),
              ButtonSegment(value: 'UNIDADES', label: Text('Unidades'), icon: Icon(Icons.inventory_2_outlined)),
            ],
            selected: {_criterio},
            onSelectionChanged: (s) {
              _criterio = s.first;
              _recargar();
            },
          ),
          DropdownButton<int>(
            value: _top,
            items: [for (final n in const [5, 10, 20, 50]) DropdownMenuItem<int>(value: n, child: Text('Top $n'))],
            onChanged: (v) {
              if (v == null) return;
              _top = v;
              _recargar();
            },
          ),
        ]),
      ),
      Expanded(
        child: VistaAsincrona<List<ProductoRanking>>(
          futuro: _futuro,
          onReintentar: _recargar,
          estaVacio: (lista) => lista.isEmpty,
          mensajeVacio: 'No hay productos con ventas.',
          constructor: (context, lista) {
            final porIngresos = _criterio == 'INGRESOS';
            double valor(ProductoRanking p) => porIngresos ? p.ingresosNetos : p.unidades.toDouble();
            final maximo = lista.fold<double>(0, (a, p) => valor(p) > a ? valor(p) : a);
            return ListView(padding: const EdgeInsets.symmetric(horizontal: 16), children: [
              for (final p in lista)
                BarraHorizontal(
                  etiqueta: '#${p.posicion}  ${p.producto}',
                  subtitulo: '${p.categoria} · ${entero(p.ventas)} ventas · margen ${porcentaje(p.margenPct)} · participación ${porcentaje(p.participacionPct)}',
                  valor: valor(p),
                  maximo: maximo,
                  texto: porIngresos ? moneda(p.ingresosNetos) : '${entero(p.unidades)} u.',
                ),
            ]);
          },
        ),
      ),
    ]);
  }
}
