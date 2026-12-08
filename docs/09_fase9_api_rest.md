# Fase 9 - API REST

Fecha de verificación: 2026-12-08 03:47

## Objetivo

Exponer mediante una API REST la información real del Data Warehouse y de la segmentación K-Means, con documentación de cada servicio, tratamiento de errores y sin credenciales en el código fuente.

## Arquitectura

- FastAPI y uvicorn sobre Python 3.13 (Python 3.13.15 | FastAPI 0.165.2 | uvicorn 0.56.0 | pyodbc 5.5.0); código en api/app (config, db, errores, consultas y rutas por recurso).
- Origen de datos: vistas bi (ventas, productos, sucursales, fechas), procedimientos rpt (ranking de productos) y vistas ml (modelo, clústeres y segmentación vigentes).
- Todas las consultas son parametrizadas; los filtros nunca se concatenan en el SQL.
- Documentación interactiva en /docs (Swagger) y contrato OpenAPI en docs/api/openapi.json.
- CORS habilitado para GET (orígenes configurables con API_CORS_ORIGINS) para la aplicación Flutter.

## Seguridad y configuración

- Login SQL de solo lectura sc360_api (sql/api/01_seguridad_api.sql): SELECT en los esquemas bi y ml y EXECUTE en rpt; sin acceso a las tablas dw ni a otras bases (verificado).
- La contraseña se genera en .env (scripts/00_preparar_entorno.ps1) y se lee al iniciar; el código fuente no contiene credenciales (verificado).
- Variables: SQL_SERVER, SQL_DB_DW, SQL_DRIVER, SQL_API_USER, SQL_API_PASSWORD, API_HOST, API_PORT y API_CORS_ORIGINS. Las variables de entorno del sistema tienen prioridad sobre .env.
- La API escucha en API_HOST=0.0.0.0 para que el emulador de Android la alcance; Windows solicita permiso en el firewall la primera vez (basta con redes privadas).

## Ejecución

- Prueba integral: pwsh scripts/13_api.ps1
- Iniciar la API: pwsh scripts/13_api.ps1 -Iniciar, luego abrir http://localhost:8000/docs (desde el emulador de Android: http://10.0.2.2:8000)

## Servicios

URL base: http://localhost:8000/api/v1. Todos los servicios usan el método GET y responden JSON.

| Servicio                | URL                        | Parámetros                                                                                        | Respuesta                                                                                                                               |
| ----------------------- | -------------------------- | ------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| Salud                   | /salud                     | -                                                                                                 | estado, version, base_datos, lineas_venta, modelo_vigente                                                                               |
| Catálogos               | /catalogos                 | -                                                                                                 | datos: sucursales, categorias, ciudades, rango_fechas, clusters                                                                         |
| Indicadores comerciales | /indicadores               | fecha_inicio, fecha_fin, id_sucursal, id_categoria                                                | datos: ingresos_netos, unidades_vendidas, clientes_con_compras, margen_comercial, cantidad_ventas, margen_pct, ticket_promedio; filtros |
| Indicadores mensuales   | /indicadores/mensual       | los mismos filtros                                                                                | datos: lista por mes (anio_mes, mes e indicadores)                                                                                      |
| Ranking de productos    | /productos/ranking         | criterio (INGRESOS o UNIDADES), top (1 a 100), fecha_inicio, fecha_fin, id_categoria, id_sucursal | datos: posicion, producto, categoria, unidades, ingresos_netos, margen, participacion_pct                                               |
| Producto                | /productos/{id_producto}   | id_producto y filtros                                                                             | datos: catálogo, indicadores, stock_total, stock_por_sucursal, tendencias                                                               |
| Sucursales              | /sucursales                | fecha_inicio, fecha_fin, id_categoria                                                             | datos: indicadores por sucursal, posicion y participacion_pct                                                                           |
| Clústeres               | /clusters                  | -                                                                                                 | modelo (k, semilla, silhouette, inercia) y datos: perfil, centros, interpretación y recomendación                                       |
| Clúster                 | /clusters/{cluster}        | cluster                                                                                           | datos: perfil y 5 clientes representativos                                                                                              |
| Segmentación            | /segmentacion              | cluster, ciudad, buscar, pagina (desde 1), tamano (1 a 200)                                       | datos: clientes con su clúster; paginacion; modelo                                                                                      |
| Cliente segmentado      | /segmentacion/{id_cliente} | id_cliente                                                                                        | datos: variables del cliente, clúster y segmento                                                                                        |

Las fechas usan el formato AAAA-MM-DD; si no se indican, se considera todo el rango con ventas.

## Ejemplos reales de respuesta

GET /api/v1/indicadores

```json
{
  "datos": {
    "ingresos_netos": 39246958.88,
    "unidades_vendidas": 58679,
    "clientes_con_compras": 500,
    "margen_comercial": 11672936.93,
    "cantidad_ventas": 9650,
    "margen_pct": 29.74,
    "ticket_promedio": 4067.04
  },
  "filtros": {
    "fecha_inicio": null,
    "fecha_fin": null,
    "id_sucursal": null,
    "id_categoria": null
  }
}
```

GET /api/v1/productos/ranking?criterio=INGRESOS&top=5

```json
{
  "datos": [
    {
      "posicion": 1,
      "id_producto": "P100",
      "producto": "Electrodomésticos 100",
      "categoria": "Electrodomésticos",
      "unidades": 681,
      "ingresos_netos": 860612.86,
      "margen_comercial": 251723.95,
      "margen_pct": 29.25,
      "ventas": 217,
      "participacion_pct": 2.19
    },
    {
      "posicion": 2,
      "id_producto": "P007",
      "producto": "Computación 007",
      "categoria": "Computación",
      "unidades": 669,
      "ingresos_netos": 850182.32,
      "margen_comercial": 252778.7,
      "margen_pct": 29.73,
      "ventas": 216,
      "participacion_pct": 2.17
    },
    {
      "posicion": 3,
      "id_producto": "P024",
      "producto": "Audio 024",
  ... (respuesta recortada)
```

GET /api/v1/sucursales

```json
{
  "datos": [
    {
      "id_sucursal": "S02",
      "sucursal": "Sucursal Quito",
      "ciudad": "QUITO",
      "ingresos_netos": 10056882.31,
      "unidades_vendidas": 15047,
      "clientes_con_compras": 498,
      "margen_comercial": 2990981.22,
      "cantidad_ventas": 2438,
      "margen_pct": 29.74,
      "ticket_promedio": 4125.05,
      "posicion": 1,
      "participacion_pct": 25.62
    },
    {
      "id_sucursal": "S03",
      "sucursal": "Sucursal Riobamba",
      "ciudad": "RIOBAMBA",
      "ingresos_netos": 10046791.64,
      "unidades_vendidas": 14912,
      "clientes_con_compras": 499,
      "margen_comercial": 2991867.22,
  ... (respuesta recortada)
```

GET /api/v1/clusters

```json
{
  "modelo": {
    "id_modelo": 2,
    "fecha": "2026-12-08T03:36:49",
    "algoritmo": "KMeans",
    "k": 3,
    "semilla": 3602026,
    "variables": "edad, gasto_total, frecuencia",
    "estandarizacion": "StandardScaler (z-score)",
    "n_clientes": 500,
    "silhouette": 0.309444,
    "inercia": 691.827373
  },
  "datos": [
    {
      "cluster": 1,
      "segmento": "Bajo valor - jóvenes",
      "clientes": 132,
      "porcentaje_clientes": 26.4,
      "gasto_promedio": 63132.26,
      "frecuencia_promedio": 16.65,
      "edad_promedio": 33.21,
      "ticket_promedio": 3791.38,
      "porcentaje_ingresos": 21.23,
      "categoria_principal": "Deportes",
      "centro_edad": 33.2121,
      "centro_gasto": 63132.2573,
      "centro_frecuencia": 16.6515,
      "centro_z_edad": -0.983112,
      "centro_z_gasto": -0.763097,
      "centro_z_frecuencia": -0.671202,
      "interpretacion": "132 clientes (26.4 %) con gasto promedio de $63,132.26, 16.6 compras en promedio, ticket de $3,791.38 y 33.2 años de edad promedio; generan el 21.2 % de los ingresos. Categoría principal: Deportes.",
      "recomendacion": "Activación: promociones de entrada, cupones por segunda compra y campañas de reactivación de bajo costo. Priorizar canales digitales y mensajes orientados a un público joven."
    },
    {
      "cluster": 2,
      "segmento": "Bajo valor - mayores",
      "clientes": 161,
      "porcentaje_clientes": 32.2,
      "gasto_promedio": 67086.28,
  ... (respuesta recortada)
```

GET /api/v1/segmentacion?pagina=1&tamano=5

```json
{
  "datos": [
    {
      "id_cliente": "C0240",
      "cliente": "Cliente sintético 0240",
      "edad": 40,
      "ciudad": "LATACUNGA",
      "gasto_total": 138247.07,
      "frecuencia": 23,
      "ticket_promedio": 6010.74,
      "cluster": 3,
      "segmento": "Alto valor",
      "distancia_centro": 2.120796
    },
    {
      "id_cliente": "C0097",
      "cliente": "Cliente sintético 0097",
      "edad": 46,
      "ciudad": "QUITO",
      "gasto_total": 133366.74,
      "frecuencia": 25,
      "ticket_promedio": 5334.67,
      "cluster": 3,
      "segmento": "Alto valor",
      "distancia_centro": 1.90867
    },
    {
      "id_cliente": "C0282",
      "cliente": "Cliente sintético 0282",
      "edad": 80,
  ... (respuesta recortada)
```

## Tratamiento de errores

Formato único: {"error": {"estado", "codigo", "mensaje", "detalle"}}. No se exponen detalles internos del servidor ni de la base de datos.

| HTTP | Código                                                                                     | Cuándo                                                                                                 |
| ---- | ------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------ |
| 400  | PARAMETRO_INVALIDO                                                                         | Tipo, formato o rango de un parámetro inválido; también los rechazos de los procedimientos almacenados |
| 400  | RANGO_FECHAS_INVALIDO                                                                      | fecha_inicio mayor que fecha_fin                                                                       |
| 404  | RECURSO_NO_ENCONTRADO                                                                      | Ruta inexistente                                                                                       |
| 404  | PRODUCTO_NO_ENCONTRADO, CLIENTE_NO_SEGMENTADO, CLUSTER_NO_ENCONTRADO, MODELO_NO_DISPONIBLE | El recurso solicitado no existe                                                                        |
| 405  | METODO_NO_PERMITIDO                                                                        | Método distinto de GET                                                                                 |
| 503  | BASE_DATOS_NO_DISPONIBLE                                                                   | No hay conexión con el Data Warehouse                                                                  |
| 500  | ERROR_BASE_DATOS, ERROR_INTERNO                                                            | Error inesperado                                                                                       |

Ejemplo 400:

```json
{
  "error": {
    "estado": 400,
    "codigo": "RANGO_FECHAS_INVALIDO",
    "mensaje": "fecha_inicio no puede ser mayor que fecha_fin.",
    "detalle": null
  }
}
```

Ejemplo 404:

```json
{
  "error": {
    "estado": 404,
    "codigo": "PRODUCTO_NO_ENCONTRADO",
    "mensaje": "No existe el producto P999.",
    "detalle": null
  }
}
```

## Verificación

Prueba integral automática (scripts/13_api.ps1): cada respuesta se compara con consultas directas al DW, además de los casos de error, la seguridad del login y la ausencia de credenciales en el código.

| Prueba                                                                                       | Esperado                   | Obtenido                   | Estado |     | --- | --- | --- | --- |
| GET /salud: HTTP 200 y estado ok                                                             | 200 ok                     | 200 ok                     | OK     |     |     |     |     |     |
| GET /catalogos: 4 sucursales y 10 categorías                                                 | 4/10                       | 4/10                       | OK     |     |     |     |     |     |
| GET /indicadores: ingresos netos = DW                                                        | 39,246,958.88              | 39,246,958.88              | OK     |     |     |     |     |     |
| GET /indicadores: unidades vendidas = DW                                                     | 58679                      | 58679                      | OK     |     |     |     |     |     |
| GET /indicadores: clientes con compras = DW                                                  | 500                        | 500                        | OK     |     |     |     |     |     |
| GET /indicadores: margen comercial = DW                                                      | 11,672,936.93              | 11,672,936.93              | OK     |     |     |     |     |     |
| GET /indicadores: cantidad de ventas = DW                                                    | 9650                       | 9650                       | OK     |     |     |     |     |     |
| GET /indicadores?id_sucursal=S01: ingresos y ventas = DW                                     | 9,553,047.65 2386          | 9,553,047.65 2386          | OK     |     |     |     |     |     |
| GET /indicadores/mensual: meses con ventas                                                   | 12                         | 12                         | OK     |     |     |     |     |     |
| GET /indicadores/mensual: suma de meses = total (redondeo)                                   | SI                         | SI                         | OK     |     |     |     |     |     |
| GET /productos/ranking (INGRESOS): puesto 1 = DW                                             | P100 860,612.86            | P100 860,612.86            | OK     |     |     |     |     |     |
| GET /productos/ranking (unidades, sin distinguir mayúsculas): puesto 1 = DW                  | 200 690                    | 200 690                    | OK     |     |     |     |     |     |
| GET /productos/P100: ingresos = DW y stock en 4 sucursales                                   | 860,612.86 4               | 860,612.86 4               | OK     |     |     |     |     |     |
| GET /sucursales: 4 sucursales                                                                | 4                          | 4                          | OK     |     |     |     |     |     |
| GET /sucursales: suma de ingresos = total y participación 100 %                              | SI                         | SI                         | OK     |     |     |     |     |     |
| GET /clusters: modelo vigente, 3 clústeres y 500 clientes                                    | 2 3 500                    | 2 3 500                    | OK     |     |     |     |     |     |
| GET /clusters/3: detalle y 5 clientes representativos                                        | 3 5                        | 3 5                        | OK     |     |     |     |     |     |
| GET /segmentacion: total, página de 5 y páginas                                              | 500 5 100                  | 500 5 100                  | OK     |     |     |     |     |     |
| GET /segmentacion?cluster=3: total = DW                                                      | 207                        | 207                        | OK     |     |     |     |     |     |
| GET /segmentacion/C0001: clúster = DW                                                        | 1                          | 1                          | OK     |     |     |     |     |     |
| Error: Rango de fechas invertido (/indicadores?fecha_inicio=2026-06-01&fecha_fin=2026-01-01) | 400 RANGO_FECHAS_INVALIDO  | 400 RANGO_FECHAS_INVALIDO  | OK     |     |     |     |     |     |
| Error: Fecha con formato inválido (/indicadores?fecha_inicio=2026-13-01)                     | 400 PARAMETRO_INVALIDO     | 400 PARAMETRO_INVALIDO     | OK     |     |     |     |     |     |
| Error: Criterio de ranking no válido (/productos/ranking?criterio=MARGEN)                    | 400 PARAMETRO_INVALIDO     | 400 PARAMETRO_INVALIDO     | OK     |     |     |     |     |     |
| Error: top fuera de rango (/productos/ranking?top=0)                                         | 400 PARAMETRO_INVALIDO     | 400 PARAMETRO_INVALIDO     | OK     |     |     |     |     |     |
| Error: Tamaño de página fuera de rango (/segmentacion?tamano=1000)                           | 400 PARAMETRO_INVALIDO     | 400 PARAMETRO_INVALIDO     | OK     |     |     |     |     |     |
| Error: Producto inexistente (/productos/P999)                                                | 404 PRODUCTO_NO_ENCONTRADO | 404 PRODUCTO_NO_ENCONTRADO | OK     |     |     |     |     |     |
| Error: Cliente sin segmentar (/segmentacion/C9999)                                           | 404 CLIENTE_NO_SEGMENTADO  | 404 CLIENTE_NO_SEGMENTADO  | OK     |     |     |     |     |     |
| Error: Clúster inexistente (/clusters/9)                                                     | 404 CLUSTER_NO_ENCONTRADO  | 404 CLUSTER_NO_ENCONTRADO  | OK     |     |     |     |     |     |
| Error: Ruta inexistente (/ruta-inexistente)                                                  | 404 RECURSO_NO_ENCONTRADO  | 404 RECURSO_NO_ENCONTRADO  | OK     |     |     |     |     |     |
| OpenAPI: rutas documentadas                                                                  | 11                         | 11                         | OK     |     |     |     |     |     |
| Login de la API: lectura de vistas bi                                                        | 0                          | 0                          | OK     |     |     |     |     |     |
| Login de la API: sin acceso a las tablas dw                                                  | denegado                   | denegado                   | OK     |     |     |     |     |     |
| Login de la API: ejecución de procedimientos rpt                                             | 0                          | 0                          | OK     |     |     |     |     |     |
| Sin credenciales en el código fuente de la API                                               | 0                          | 0                          | OK     |     |     |     |     |     |

## Evidencias

- evidencias/fase9/api.txt y evidencias/fase9/respuestas/*.json
- docs/api/openapi.json

## Criterios de cierre

- [x] API que consulta información real del DW y de los resultados de K-Means
- [x] Servicios de indicadores comerciales, productos, sucursales, clústeres y segmentación
- [x] URL, método, parámetros, estructura JSON y tratamiento de errores documentados
- [x] Sin credenciales en el código fuente
