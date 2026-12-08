# Fase 7 - Dashboard en Power BI

Fecha de verificación: 2026-12-08 03:30

## Objetivo

Implementar un dashboard en Power BI conectado al Data Warehouse con los indicadores, visualizaciones y filtros exigidos, con relaciones correctas, y demostrar que tras una nueva carga y la actualización del reporte los indicadores reflejan los datos del DW.

## Entregables

- powerbi/SC360_Dashboard.pbix (archivo exigido por el enunciado)
- powerbi/SC360_Dashboard.pbip (proyecto en texto: modelo TMDL y reporte PBIR, versionable)
- scripts/powerbi/generar_pbip.ps1 (genera el proyecto) y sql/dw/11_vistas_bi.sql (vistas de consumo)

## Modelo semántico

- Origen: vistas del esquema bi de SC360_DW, en modo importación. Los parámetros Servidor y BaseDatos (Transformar datos > Administrar parámetros) permiten apuntar a otro servidor; la conexión usa autenticación de Windows y el archivo no guarda credenciales.
- Tablas: Ventas (hecho, una fila por línea de venta), Tendencias e Inventario (hechos de otra granularidad), Fecha, Cliente, Producto (con categoría) y Sucursal; tabla Medidas para los cálculos.
- Relaciones: 8 de muchos a uno con filtro en una sola dirección (modelo estrella). Tendencias e Inventario se relacionan solo con dimensiones compartidas, por lo que no se duplican importes.
- Fecha marcada como tabla de fechas; meses y días ordenados cronológicamente; fecha y hora automáticas de Power BI desactivadas.
- Claves sustitutas ocultas; Ventas[IdVenta] combina sistema de origen e id de venta para contar ventas igual que el DW.

```mermaid
erDiagram
    Fecha ||--o{ Ventas : sk_fecha
    Cliente ||--o{ Ventas : sk_cliente
    Producto ||--o{ Ventas : sk_producto
    Sucursal ||--o{ Ventas : sk_sucursal
    Producto ||--o{ Tendencias : sk_producto
    Fecha ||--o{ Tendencias : sk_fecha
    Producto ||--o{ Inventario : sk_producto
    Sucursal ||--o{ Inventario : sk_sucursal
```

Medidas:

| Medida                       | Expresion                                                                                                                                                                           | Formato    |     | --- | --- | --- |
| Ingresos Netos               | `SUM ( Ventas[TotalNeto] )`                                                                                                                                                         | `\$#,0.00` |     |     |     |     |
| Unidades Vendidas            | `SUM ( Ventas[Cantidad] )`                                                                                                                                                          | `#,0`      |     |     |     |     |
| Clientes con Compras         | `DISTINCTCOUNT ( Ventas[sk_cliente] )`                                                                                                                                              | `#,0`      |     |     |     |     |
| Margen Comercial             | `SUM ( Ventas[MargenComercial] )`                                                                                                                                                   | `\$#,0.00` |     |     |     |     |
| Cantidad de Ventas           | `DISTINCTCOUNT ( Ventas[IdVenta] )`                                                                                                                                                 | `#,0`      |     |     |     |     |
| Total Bruto                  | `SUM ( Ventas[TotalBruto] )`                                                                                                                                                        | `\$#,0.00` |     |     |     |     |
| Descuentos                   | `[Total Bruto] - [Ingresos Netos]`                                                                                                                                                  | `\$#,0.00` |     |     |     |     |
| Margen %                     | `DIVIDE ( [Margen Comercial], [Ingresos Netos] )`                                                                                                                                   | `0.00%`    |     |     |     |     |
| Ticket Promedio              | `DIVIDE ( [Ingresos Netos], [Cantidad de Ventas] )`                                                                                                                                 | `\$#,0.00` |     |     |     |     |
| Ingresos por Cliente         | `DIVIDE ( [Ingresos Netos], [Clientes con Compras] )`                                                                                                                               | `\$#,0.00` |     |     |     |     |
| Compras por Cliente          | `DIVIDE ( [Cantidad de Ventas], [Clientes con Compras] )`                                                                                                                           | `#,0.00`   |     |     |     |     |
| Ingresos Mes Anterior        | `CALCULATE ( [Ingresos Netos], DATEADD ( Fecha[Fecha], -1, MONTH ) )`                                                                                                               | `\$#,0.00` |     |     |     |     |
| Variación Mensual %          | `DIVIDE ( [Ingresos Netos] - [Ingresos Mes Anterior], [Ingresos Mes Anterior] )`                                                                                                    | `0.00%`    |     |     |     |     |
| Stock Total                  | `SUM ( Inventario[Stock] )`                                                                                                                                                         | `#,0`      |     |     |     |     |
| Factor de Tendencia Promedio | `AVERAGE ( Tendencias[FactorTendencia] )`                                                                                                                                           | `0.00%`    |     |     |     |     |
| Ingresos Top 10 Productos    | `VAR _Posicion = RANKX ( ALLSELECTED ( Producto[Producto] ), [Ingresos Netos], , DESC, DENSE ) RETURN IF ( NOT ISBLANK ( [Ingresos Netos] ) && _Posicion <= 10, [Ingresos Netos] )` | `\$#,0.00` |     |     |     |     |

## Reporte (página Resumen comercial)

| Requisito del enunciado                                                                               | Visual                                                                    |
| ----------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------- |
| Ingresos netos, unidades vendidas, clientes únicos con compras, margen comercial y cantidad de ventas | 5 tarjetas                                                                |
| Evolución mensual de ventas                                                                           | Líneas: ingresos netos y margen por mes                                   |
| Ranking de productos                                                                                  | Barras: top 10 productos por ingresos (respeta los filtros)               |
| Rendimiento comercial por sucursal                                                                    | Columnas: ingresos netos y margen por sucursal                            |
| Distribución de ingresos por categoría                                                                | Gráfico de anillo                                                         |
| Comportamiento comercial de clientes                                                                  | Tabla: cliente, ciudad, rango de edad, ventas, ingresos y ticket promedio |
| Filtros de rango de fechas, sucursal y categoría                                                      | 3 segmentadores                                                           |

![Dashboard](../evidencias/fase7/dashboard.png)

## Validación contra el Data Warehouse

Indicadores sin filtros (coinciden con las tarjetas y con la fila Total de la tabla de clientes):

| Indicador          | ValorEnElDW   |     | --- | --- |
| IngresosNetos      | 39,246,958.88 |     |     |     |
| UnidadesVendidas   | 58,679.00     |     |     |     |
| ClientesConCompras | 500.00        |     |     |     |
| MargenComercial    | 11,672,936.93 |     |     |     |
| CantidadDeVentas   | 9,650.00      |     |     |     |

Valores esperados con filtros, calculados en el DW y comparados con el dashboard:

```text
Caso                                  IngresosNetos Unidades Clientes Margen        Ventas
----                                  ------------- -------- -------- ------        ------
1. Sin filtros                        39,246,958.88 58,679        500 11,672,936.93 9,650
2. Sucursal = Sucursal Quito          10,056,882.31 15,047        498 2,990,981.22  2,438
3. Categoría = Deportes               5,565,389.49  6,004         483 1,656,334.35  1,863
4. Fecha 01/03/2026 a 31/03/2026      3,364,397.39  5,127         411 1,000,183.62  860
5. Mar 2026 + Sucursal Ambato + Audio 89,659.64     125            34 27,749.88     34
```

## Demostración de actualización

Se agregó una venta de prueba (SV-DEMO-0001: 10 unidades de P001 con 10 % de descuento) en la fuente operacional de SQL Server, se ejecutó el paquete SSIS (carga incremental de 1 línea) y se actualizó el reporte. Los indicadores pasaron a reflejar el DW:

| Indicador          | Antes         | Despues       | Diferencia |     | --- | --- | --- | --- |
| IngresosNetos      | 39,246,958.88 | 39,253,379.93 | 6,421.05   |     |     |     |     |     |
| UnidadesVendidas   | 58,679.00     | 58,689.00     | 10.00      |     |     |     |     |     |
| ClientesConCompras | 500.00        | 500.00        | 0.00       |     |     |     |     |     |
| MargenComercial    | 11,672,936.93 | 11,674,720.58 | 1,783.65   |     |     |     |     |     |
| CantidadDeVentas   | 9,650.00      | 9,651.00      | 1.00       |     |     |     |     |     |

Después se revirtió la venta (fuente y DW), se verificó el DW contra las fuentes con SSIS y se actualizó el reporte nuevamente. Reproducible con pwsh scripts/11_demo_actualizacion.ps1 -Agregar y luego -Revertir.

![Dashboard actualizado](../evidencias/fase7/dashboard_actualizado.png)

## Reproducción

1. pwsh scripts/powerbi/generar_pbip.ps1 (o usar el proyecto ya versionado)
2. Abrir powerbi/SC360_Dashboard.pbip (o el .pbix) y pulsar Actualizar; credenciales de Windows
3. Para otro servidor: Transformar datos > Administrar parámetros > Servidor / BaseDatos

## Evidencias

- evidencias/fase7/valores_esperados.txt, pruebas_filtros_esperado.txt y demostracion_actualizacion.txt
- evidencias/fase7/dashboard.png y dashboard_actualizado.png

## Criterios de cierre

- [x] Dashboard conectado al Data Warehouse
- [x] Indicadores: ingresos netos, unidades vendidas, clientes únicos con compras, margen comercial y cantidad de ventas
- [x] Evolución mensual, ranking de productos, rendimiento por sucursal, distribución por categoría y comportamiento de clientes
- [x] Filtros de rango de fechas, sucursal y categoría; relaciones del modelo configuradas
- [x] Tras una nueva carga y actualización, los indicadores reflejan el DW
