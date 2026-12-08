# Fase 6 - Procedimientos almacenados parametrizados

Fecha de verificación: 2026-12-08 02:56

## Objetivo

Implementar tres procedimientos parametrizados sobre el Data Warehouse (ventas e ingresos netos por rango de fechas, ranking de productos y comportamiento comercial de clientes) y validar sus resultados contra la información almacenada.

## Diseño

- Esquema rpt del DW; scripts en sql/procedimientos (01 a 03) e instalación y validación con pwsh scripts/10_procedimientos.ps1.
- Parámetros validados al inicio, con mensajes en español y códigos de error documentados (THROW 501xx).
- Filtros opcionales mediante parámetros NULL, sin SQL dinámico: no hay riesgo de inyección.
- Rango de fechas inclusivo, resuelto con Dim_Fecha.
- Ventas = combinación de sistema de origen e identificador de venta (no líneas de detalle), la misma regla que usarán Power BI, K-Means y la API.
- Importes desde las medidas calculadas del DW (total_neto, margen_comercial), redondeados a 2 decimales en la salida.
- OPTION (RECOMPILE) para planes adecuados a cada combinación de filtros.

## rpt.usp_ventas_por_rango

| Parámetro       | Tipo        | Obligatorio | Descripción                  |
| --------------- | ----------- | ----------- | ---------------------------- |
| @fecha_inicio   | date        | Sí          | Inicio del rango (inclusive) |
| @fecha_fin      | date        | Sí          | Fin del rango (inclusive)    |
| @agrupacion     | varchar(10) | No (MES)    | DIA, MES o TOTAL             |
| @id_sucursal    | varchar(12) | No          | Filtra por sucursal          |
| @sistema_origen | varchar(10) | No          | ODOO, SQLSERVER o CSV        |

Devuelve por periodo: ventas, líneas, unidades, total bruto, descuentos, ingresos netos, costo total, margen comercial, margen %, ticket promedio y clientes. Errores: 50101 fechas obligatorias, 50102 rango invertido, 50103 agrupación no válida, 50104 sistema de origen no válido.

Ejemplo (EXEC rpt.usp_ventas_por_rango '2025-12-01', '2026-11-30', 'MES'):

| periodo | ventas | lineas | unidades | ingresos_netos | margen_comercial | margen_pct | ticket_promedio | clientes |     | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 2025-12 | 815    | 1695   | 5018     | 3367560.42     | 1003398.83       | 29.80      | 4131.98         | 400      |     |     |     |     |     |     |     |     |     |     |
| 2026-01 | 821    | 1697   | 5197     | 3580481.22     | 1063199.57       | 29.69      | 4361.12         | 411      |     |     |     |     |     |     |     |     |     |     |
| 2026-02 | 725    | 1483   | 4406     | 3011648.47     | 904346.85        | 30.03      | 4154.00         | 381      |     |     |     |     |     |     |     |     |     |     |
| 2026-03 | 860    | 1748   | 5127     | 3364397.39     | 1000183.62       | 29.73      | 3912.09         | 411      |     |     |     |     |     |     |     |     |     |     |
| 2026-04 | 800    | 1614   | 4729     | 3208183.51     | 952468.04        | 29.69      | 4010.23         | 406      |     |     |     |     |     |     |     |     |     |     |
| 2026-05 | 837    | 1717   | 5197     | 3417472.74     | 1005382.80       | 29.42      | 4083.00         | 406      |     |     |     |     |     |     |     |     |     |     |
| 2026-06 | 770    | 1564   | 4667     | 3126236.89     | 928725.53        | 29.71      | 4060.05         | 388      |     |     |     |     |     |     |     |     |     |     |
| 2026-07 | 854    | 1708   | 5121     | 3394714.91     | 1009707.77       | 29.74      | 3975.08         | 415      |     |     |     |     |     |     |     |     |     |     |
| 2026-08 | 774    | 1580   | 4723     | 3114058.40     | 925329.52        | 29.71      | 4023.33         | 396      |     |     |     |     |     |     |     |     |     |     |
| 2026-09 | 814    | 1644   | 4966     | 3229413.16     | 964098.57        | 29.85      | 3967.34         | 410      |     |     |     |     |     |     |     |     |     |     |
| 2026-10 | 805    | 1609   | 4751     | 3197611.48     | 952870.41        | 29.80      | 3972.19         | 393      |     |     |     |     |     |     |     |     |     |     |
| 2026-11 | 775    | 1591   | 4777     | 3235180.29     | 963225.42        | 29.77      | 4174.43         | 395      |     |     |     |     |     |     |     |     |     |     |

## rpt.usp_ranking_productos

| Parámetro     | Tipo        | Obligatorio   | Descripción                              |
| ------------- | ----------- | ------------- | ---------------------------------------- |
| @fecha_inicio | date        | Sí            | Inicio del rango (inclusive)             |
| @fecha_fin    | date        | Sí            | Fin del rango (inclusive)                |
| @criterio     | varchar(10) | No (INGRESOS) | INGRESOS o UNIDADES                      |
| @top          | int         | No (10)       | 1 a 1000; los empates comparten posición |
| @id_categoria | varchar(12) | No            | Filtra por categoría                     |
| @id_sucursal  | varchar(12) | No            | Filtra por sucursal                      |

Devuelve: posición, producto, categoría, unidades, ingresos netos, margen, margen %, ventas y participación % según el criterio. Errores: 50111, 50112, 50113 criterio no válido, 50114 @top fuera de rango.

Ejemplo por ingresos (top 5):

| posicion | id_producto | producto              | categoria         | unidades | ingresos_netos | margen_pct | participacion_pct |     | --- | --- | --- | --- | --- | --- | --- | --- |
| 1        | P100        | Electrodomésticos 100 | Electrodomésticos | 681      | 860612.86      | 29.25      | 2.19              |     |     |     |     |     |     |     |     |     |
| 2        | P007        | Computación 007       | Computación       | 669      | 850182.32      | 29.73      | 2.17              |     |     |     |     |     |     |     |     |     |
| 3        | P024        | Audio 024             | Audio             | 620      | 837148.31      | 29.89      | 2.13              |     |     |     |     |     |     |     |     |     |
| 4        | P028        | Audio 028             | Audio             | 682      | 827901.79      | 29.42      | 2.11              |     |     |     |     |     |     |     |     |     |
| 5        | P045        | Deportes 045          | Deportes          | 690      | 800715.77      | 30.56      | 2.04              |     |     |     |     |     |     |     |     |     |

Ejemplo por unidades (top 5):

| posicion | id_producto | producto              | categoria         | unidades | ingresos_netos | participacion_pct |     | --- | --- | --- | --- | --- | --- | --- |
| 1        | P045        | Deportes 045          | Deportes          | 690      | 800715.77      | 1.18              |     |     |     |     |     |     |     |     |
| 2        | P028        | Audio 028             | Audio             | 682      | 827901.79      | 1.16              |     |     |     |     |     |     |     |     |
| 2        | P060        | Moda 060              | Moda              | 682      | 283969.76      | 1.16              |     |     |     |     |     |     |     |     |
| 4        | P100        | Electrodomésticos 100 | Electrodomésticos | 681      | 860612.86      | 1.16              |     |     |     |     |     |     |     |     |
| 5        | P007        | Computación 007       | Computación       | 669      | 850182.32      | 1.14              |     |     |     |     |     |     |     |     |

## rpt.usp_comportamiento_clientes

| Parámetro     | Tipo         | Obligatorio | Descripción                    |
| ------------- | ------------ | ----------- | ------------------------------ |
| @fecha_inicio | date         | Sí          | Inicio del periodo (inclusive) |
| @fecha_fin    | date         | Sí          | Fin del periodo (inclusive)    |
| @orden        | varchar(12)  | No (GASTO)  | GASTO, FRECUENCIA o RECENCIA   |
| @top          | int          | No (todos)  | Limita la cantidad de clientes |
| @ciudad       | nvarchar(50) | No          | Filtra por ciudad del cliente  |

Devuelve por cliente con compras en el periodo: compras (ventas distintas), líneas, unidades, gasto total, ticket promedio, margen, primera y última compra, días desde la última compra, sucursales, productos distintos y categoría preferida. Errores: 50121, 50122, 50123 orden no válido, 50124 @top fuera de rango.

Ejemplo (top 5 por gasto, 2026-03-01 a 2026-03-31):

| posicion | id_cliente | cliente                | edad | ciudad    | compras | gasto_total | ticket_promedio | dias_desde_ultima_compra | categoria_preferida |     | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1        | C0414      | Cliente sintético 0414 | 39   | LATACUNGA | 8       | 39871.55    | 4983.94         | 3                        | Oficina             |     |     |     |     |     |     |     |     |     |     |     |
| 2        | C0238      | Cliente sintético 0238 | 48   | AMBATO    | 4       | 34197.37    | 8549.34         | 0                        | Audio               |     |     |     |     |     |     |     |     |     |     |     |
| 3        | C0018      | Cliente sintético 0018 | 75   | LATACUNGA | 5       | 30888.46    | 6177.69         | 8                        | Deportes            |     |     |     |     |     |     |     |     |     |     |     |
| 4        | C0258      | Cliente sintético 0258 | 63   | RIOBAMBA  | 4       | 29093.96    | 7273.49         | 1                        | Accesorios          |     |     |     |     |     |     |     |     |     |     |     |
| 5        | C0279      | Cliente sintético 0279 | 31   | RIOBAMBA  | 5       | 26476.67    | 5295.33         | 4                        | Deportes            |     |     |     |     |     |     |     |     |     |     |     |

## Validación contra el Data Warehouse

sql/procedimientos/04_validar_procedimientos.sql compara cada procedimiento con consultas directas al DW; los importes agrupados admiten 1 centavo de redondeo por grupo.

| Prueba                                                                   | Esperado    | Obtenido    | Estado |     | --- | --- | --- | --- |
| Ventas por rango (TOTAL): ingresos netos = DW                            | 39246958.88 | 39246958.88 | OK     |     |     |     |     |     |
| Ventas por rango (TOTAL): margen comercial = DW                          | 11672936.93 | 11672936.93 | OK     |     |     |     |     |     |
| Ventas por rango (TOTAL): ventas distintas = DW                          | 9650        | 9650        | OK     |     |     |     |     |     |
| Ventas por rango (TOTAL): unidades = DW                                  | 58679       | 58679       | OK     |     |     |     |     |     |
| Ventas por rango (TOTAL): clientes = DW                                  | 500         | 500         | OK     |     |     |     |     |     |
| Ventas por rango (TOTAL): descuentos = bruto - neto                      | 3174513.03  | 3174513.03  | OK     |     |     |     |     |     |
| Ventas por rango (MES): meses con ventas                                 | 12          | 12          | OK     |     |     |     |     |     |
| Ventas por rango (MES): suma de meses = total (redondeo)                 | SI          | SI          | OK     |     |     |     |     |     |
| Ventas por rango (MES): suma de ventas mensuales = total                 | 9650        | 9650        | OK     |     |     |     |     |     |
| Ventas por rango (DIA): suma de unidades diarias = total                 | 58679       | 58679       | OK     |     |     |     |     |     |
| Ventas por rango (DIA): suma de líneas diarias = total                   | 19650       | 19650       | OK     |     |     |     |     |     |
| Ventas por rango (filtro sucursal): suma de sucursales = total de ventas | 9650        | 9650        | OK     |     |     |     |     |     |
| Ventas por rango (filtro sucursal): suma de ingresos = total (redondeo)  | SI          | SI          | OK     |     |     |     |     |     |
| Ventas por rango (filtro sistema ODOO): líneas                           | 9000        | 9000        | OK     |     |     |     |     |     |
| Ventas por rango (un mes): ingresos netos = DW                           | 3364397.39  | 3364397.39  | OK     |     |     |     |     |     |
| Ranking (INGRESOS): productos con ventas                                 | 100         | 100         | OK     |     |     |     |     |     |
| Ranking (INGRESOS): ingresos del puesto 1 = máximo del DW                | 860612.86   | 860612.86   | OK     |     |     |     |     |     |
| Ranking (INGRESOS): suma de productos = total (redondeo)                 | SI          | SI          | OK     |     |     |     |     |     |
| Ranking (INGRESOS): participación suma 100 %                             | SI          | SI          | OK     |     |     |     |     |     |
| Ranking (INGRESOS): orden descendente                                    | 0           | 0           | OK     |     |     |     |     |     |
| Ranking (UNIDADES): unidades del puesto 1 = máximo del DW                | 690         | 690         | OK     |     |     |     |     |     |
| Ranking (UNIDADES): suma de unidades = total                             | 58679       | 58679       | OK     |     |     |     |     |     |
| Ranking (@top = 5): al menos 5 filas y todas con posición <= 5           | SI          | SI          | OK     |     |     |     |     |     |
| Ranking (filtro categoría): productos de la categoría                    | 10          | 10          | OK     |     |     |     |     |     |
| Clientes: clientes con compras = DW                                      | 500         | 500         | OK     |     |     |     |     |     |
| Clientes: suma de compras = ventas distintas del DW                      | 9650        | 9650        | OK     |     |     |     |     |     |
| Clientes: suma de gasto = ingresos netos (redondeo)                      | SI          | SI          | OK     |     |     |     |     |     |
| Clientes (GASTO): gasto del puesto 1 = máximo del DW                     | 138247.07   | 138247.07   | OK     |     |     |     |     |     |
| Clientes: categoría preferida informada                                  | 0           | 0           | OK     |     |     |     |     |     |
| Clientes (FRECUENCIA): compras del puesto 1 = máximo del DW              | 30          | 30          | OK     |     |     |     |     |     |
| Clientes (RECENCIA): puesto 1 compró el último día                       | 2026-11-30  | 2026-11-30  | OK     |     |     |     |     |     |
| Clientes (filtro ciudad): clientes con compras de la ciudad              | 131         | 131         | OK     |     |     |     |     |     |
| Clientes (un mes): clientes con compras en el mes                        | 411         | 411         | OK     |     |     |     |     |     |
| Parámetros: ventas con fecha inicial mayor que la final                  | 50102       | 50102       | OK     |     |     |     |     |     |
| Parámetros: agrupación no válida                                         | 50103       | 50103       | OK     |     |     |     |     |     |
| Parámetros: criterio de ranking no válido                                | 50113       | 50113       | OK     |     |     |     |     |     |
| Parámetros: @top fuera de rango                                          | 50114       | 50114       | OK     |     |     |     |     |     |
| Parámetros: clientes sin fecha inicial                                   | 50121       | 50121       | OK     |     |     |     |     |     |
| Parámetros: orden de clientes no válido                                  | 50123       | 50123       | OK     |     |     |     |     |     |

## Evidencias

- evidencias/fase6/procedimientos.txt

## Criterios de cierre

- [x] Ventas e ingresos netos por rango de fechas
- [x] Ranking de productos según ingresos o unidades vendidas
- [x] Comportamiento comercial de clientes según un periodo determinado
- [x] Procedimientos parametrizados con validación de parámetros
- [x] Resultados validados contra la información almacenada en el DW
