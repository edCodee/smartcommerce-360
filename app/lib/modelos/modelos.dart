/// Modelos de la API REST de SmartCommerce 360. Todos se construyen desde las respuestas JSON.
double _d(dynamic v) => v == null ? 0 : (v as num).toDouble();
int _i(dynamic v) => v == null ? 0 : (v as num).toInt();
String _s(dynamic v) => v == null ? '' : '$v';
List<Map<String, dynamic>> _lista(dynamic v) => v is List ? v.cast<Map<String, dynamic>>() : const [];

class Filtros {
  const Filtros({this.fechaInicio, this.fechaFin, this.idSucursal, this.idCategoria});

  final DateTime? fechaInicio;
  final DateTime? fechaFin;
  final String? idSucursal;
  final String? idCategoria;

  static String? _fecha(DateTime? d) => d == null
      ? null
      : '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Map<String, String?> parametros() => {
        'fecha_inicio': _fecha(fechaInicio),
        'fecha_fin': _fecha(fechaFin),
        'id_sucursal': idSucursal,
        'id_categoria': idCategoria,
      };
}

class Indicadores {
  const Indicadores({
    required this.ingresosNetos,
    required this.unidadesVendidas,
    required this.clientesConCompras,
    required this.margenComercial,
    required this.cantidadVentas,
    required this.margenPct,
    required this.ticketPromedio,
  });

  factory Indicadores.desdeJson(Map<String, dynamic> j) => Indicadores(
        ingresosNetos: _d(j['ingresos_netos']),
        unidadesVendidas: _i(j['unidades_vendidas']),
        clientesConCompras: _i(j['clientes_con_compras']),
        margenComercial: _d(j['margen_comercial']),
        cantidadVentas: _i(j['cantidad_ventas']),
        margenPct: _d(j['margen_pct']),
        ticketPromedio: _d(j['ticket_promedio']),
      );

  final double ingresosNetos;
  final int unidadesVendidas;
  final int clientesConCompras;
  final double margenComercial;
  final int cantidadVentas;
  final double margenPct;
  final double ticketPromedio;

  bool get vacio => cantidadVentas == 0;
}

class IndicadorMensual {
  const IndicadorMensual({required this.anioMes, required this.mes, required this.ingresosNetos, required this.margenComercial, required this.unidades, required this.ventas});

  factory IndicadorMensual.desdeJson(Map<String, dynamic> j) => IndicadorMensual(
        anioMes: _s(j['anio_mes']),
        mes: _s(j['mes']),
        ingresosNetos: _d(j['ingresos_netos']),
        margenComercial: _d(j['margen_comercial']),
        unidades: _i(j['unidades_vendidas']),
        ventas: _i(j['cantidad_ventas']),
      );

  final String anioMes;
  final String mes;
  final double ingresosNetos;
  final double margenComercial;
  final int unidades;
  final int ventas;
}

class ProductoRanking {
  const ProductoRanking({required this.posicion, required this.idProducto, required this.producto, required this.categoria, required this.unidades,
      required this.ingresosNetos, required this.margenComercial, required this.margenPct, required this.ventas, required this.participacionPct});

  factory ProductoRanking.desdeJson(Map<String, dynamic> j) => ProductoRanking(
        posicion: _i(j['posicion']),
        idProducto: _s(j['id_producto']),
        producto: _s(j['producto']),
        categoria: _s(j['categoria']),
        unidades: _i(j['unidades']),
        ingresosNetos: _d(j['ingresos_netos']),
        margenComercial: _d(j['margen_comercial']),
        margenPct: _d(j['margen_pct']),
        ventas: _i(j['ventas']),
        participacionPct: _d(j['participacion_pct']),
      );

  final int posicion;
  final String idProducto;
  final String producto;
  final String categoria;
  final int unidades;
  final double ingresosNetos;
  final double margenComercial;
  final double margenPct;
  final int ventas;
  final double participacionPct;
}

class SucursalRendimiento {
  const SucursalRendimiento({required this.idSucursal, required this.sucursal, required this.ciudad, required this.ingresosNetos, required this.margenComercial,
      required this.unidades, required this.clientes, required this.ventas, required this.ticketPromedio, required this.margenPct, required this.participacionPct, required this.posicion});

  factory SucursalRendimiento.desdeJson(Map<String, dynamic> j) => SucursalRendimiento(
        idSucursal: _s(j['id_sucursal']),
        sucursal: _s(j['sucursal']),
        ciudad: _s(j['ciudad']),
        ingresosNetos: _d(j['ingresos_netos']),
        margenComercial: _d(j['margen_comercial']),
        unidades: _i(j['unidades_vendidas']),
        clientes: _i(j['clientes_con_compras']),
        ventas: _i(j['cantidad_ventas']),
        ticketPromedio: _d(j['ticket_promedio']),
        margenPct: _d(j['margen_pct']),
        participacionPct: _d(j['participacion_pct']),
        posicion: _i(j['posicion']),
      );

  final String idSucursal;
  final String sucursal;
  final String ciudad;
  final double ingresosNetos;
  final double margenComercial;
  final int unidades;
  final int clientes;
  final int ventas;
  final double ticketPromedio;
  final double margenPct;
  final double participacionPct;
  final int posicion;
}

class ModeloSegmentacion {
  const ModeloSegmentacion({required this.idModelo, required this.fecha, required this.k, required this.semilla, required this.variables, required this.nClientes, required this.silhouette});

  factory ModeloSegmentacion.desdeJson(Map<String, dynamic> j) => ModeloSegmentacion(
        idModelo: _i(j['id_modelo']),
        fecha: _s(j['fecha']),
        k: _i(j['k']),
        semilla: _i(j['semilla']),
        variables: _s(j['variables']),
        nClientes: _i(j['n_clientes']),
        silhouette: _d(j['silhouette']),
      );

  final int idModelo;
  final String fecha;
  final int k;
  final int semilla;
  final String variables;
  final int nClientes;
  final double silhouette;
}

class ClusterResumen {
  const ClusterResumen({required this.cluster, required this.segmento, required this.clientes, required this.porcentajeClientes, required this.gastoPromedio,
      required this.frecuenciaPromedio, required this.edadPromedio, required this.ticketPromedio, required this.porcentajeIngresos, required this.categoriaPrincipal,
      required this.interpretacion, required this.recomendacion});

  factory ClusterResumen.desdeJson(Map<String, dynamic> j) => ClusterResumen(
        cluster: _i(j['cluster']),
        segmento: _s(j['segmento']),
        clientes: _i(j['clientes']),
        porcentajeClientes: _d(j['porcentaje_clientes']),
        gastoPromedio: _d(j['gasto_promedio']),
        frecuenciaPromedio: _d(j['frecuencia_promedio']),
        edadPromedio: _d(j['edad_promedio']),
        ticketPromedio: _d(j['ticket_promedio']),
        porcentajeIngresos: _d(j['porcentaje_ingresos']),
        categoriaPrincipal: _s(j['categoria_principal']),
        interpretacion: _s(j['interpretacion']),
        recomendacion: _s(j['recomendacion']),
      );

  final int cluster;
  final String segmento;
  final int clientes;
  final double porcentajeClientes;
  final double gastoPromedio;
  final double frecuenciaPromedio;
  final double edadPromedio;
  final double ticketPromedio;
  final double porcentajeIngresos;
  final String categoriaPrincipal;
  final String interpretacion;
  final String recomendacion;
}

class ResumenClusters {
  const ResumenClusters({required this.modelo, required this.clusters});

  factory ResumenClusters.desdeJson(Map<String, dynamic> j) => ResumenClusters(
        modelo: ModeloSegmentacion.desdeJson(j['modelo'] as Map<String, dynamic>),
        clusters: _lista(j['datos']).map(ClusterResumen.desdeJson).toList(),
      );

  final ModeloSegmentacion modelo;
  final List<ClusterResumen> clusters;
}

class ClienteSegmentado {
  const ClienteSegmentado({required this.idCliente, required this.cliente, required this.edad, required this.ciudad, required this.gastoTotal, required this.frecuencia,
      required this.ticketPromedio, required this.cluster, required this.segmento, required this.distanciaCentro});

  factory ClienteSegmentado.desdeJson(Map<String, dynamic> j) => ClienteSegmentado(
        idCliente: _s(j['id_cliente']),
        cliente: _s(j['cliente']),
        edad: _i(j['edad']),
        ciudad: _s(j['ciudad']),
        gastoTotal: _d(j['gasto_total']),
        frecuencia: _i(j['frecuencia']),
        ticketPromedio: _d(j['ticket_promedio']),
        cluster: _i(j['cluster']),
        segmento: _s(j['segmento']),
        distanciaCentro: _d(j['distancia_centro']),
      );

  final String idCliente;
  final String cliente;
  final int edad;
  final String ciudad;
  final double gastoTotal;
  final int frecuencia;
  final double ticketPromedio;
  final int cluster;
  final String segmento;
  final double distanciaCentro;
}

class PaginaClientes {
  const PaginaClientes({required this.clientes, required this.pagina, required this.tamano, required this.total, required this.paginas});

  factory PaginaClientes.desdeJson(Map<String, dynamic> j) {
    final p = j['paginacion'] as Map<String, dynamic>;
    return PaginaClientes(
      clientes: _lista(j['datos']).map(ClienteSegmentado.desdeJson).toList(),
      pagina: _i(p['pagina']),
      tamano: _i(p['tamano']),
      total: _i(p['total']),
      paginas: _i(p['paginas']),
    );
  }

  final List<ClienteSegmentado> clientes;
  final int pagina;
  final int tamano;
  final int total;
  final int paginas;
}

class OpcionCatalogo {
  const OpcionCatalogo(this.id, this.nombre);

  final String id;
  final String nombre;
}

class Catalogos {
  const Catalogos({required this.sucursales, required this.categorias, required this.clusters, this.fechaDesde, this.fechaHasta});

  factory Catalogos.desdeJson(Map<String, dynamic> d) {
    final rango = d['rango_fechas'] is Map<String, dynamic> ? d['rango_fechas'] as Map<String, dynamic> : const <String, dynamic>{};
    return Catalogos(
      sucursales: _lista(d['sucursales']).map((e) => OpcionCatalogo(_s(e['id_sucursal']), _s(e['nombre']))).toList(),
      categorias: _lista(d['categorias']).map((e) => OpcionCatalogo(_s(e['id_categoria']), _s(e['nombre']))).toList(),
      clusters: _lista(d['clusters']).map((e) => OpcionCatalogo(_s(e['cluster']), _s(e['segmento']))).toList(),
      fechaDesde: rango['desde'] == null ? null : DateTime.parse(rango['desde'] as String),
      fechaHasta: rango['hasta'] == null ? null : DateTime.parse(rango['hasta'] as String),
    );
  }

  final List<OpcionCatalogo> sucursales;
  final List<OpcionCatalogo> categorias;
  final List<OpcionCatalogo> clusters;
  final DateTime? fechaDesde;
  final DateTime? fechaHasta;
}
