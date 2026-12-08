import '../modelos/modelos.dart';
import 'cliente_api.dart';

List<Map<String, dynamic>> _datos(Map<String, dynamic> r) => (r['datos'] as List).cast<Map<String, dynamic>>();

Future<Catalogos> obtenerCatalogos() async =>
    Catalogos.desdeJson((await api.obtener('/catalogos'))['datos'] as Map<String, dynamic>);

Future<Indicadores> obtenerIndicadores(Filtros f) async =>
    Indicadores.desdeJson((await api.obtener('/indicadores', f.parametros()))['datos'] as Map<String, dynamic>);

Future<List<IndicadorMensual>> obtenerMensual(Filtros f) async =>
    _datos(await api.obtener('/indicadores/mensual', f.parametros())).map(IndicadorMensual.desdeJson).toList();

Future<List<ProductoRanking>> obtenerRanking(String criterio, int top) async =>
    _datos(await api.obtener('/productos/ranking', {'criterio': criterio, 'top': '$top'})).map(ProductoRanking.desdeJson).toList();

Future<List<SucursalRendimiento>> obtenerSucursales() async =>
    _datos(await api.obtener('/sucursales')).map(SucursalRendimiento.desdeJson).toList();

Future<ResumenClusters> obtenerClusters() async => ResumenClusters.desdeJson(await api.obtener('/clusters'));

Future<PaginaClientes> obtenerClientes({int? cluster, String? buscar, int pagina = 1, int tamano = 20}) async =>
    PaginaClientes.desdeJson(await api.obtener('/segmentacion', {
      'cluster': cluster?.toString(),
      'buscar': buscar,
      'pagina': '$pagina',
      'tamano': '$tamano',
    }));
