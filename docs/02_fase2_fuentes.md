# Fase 2 - Fuente operacional SQL Server, archivos CSV y correspondencia de claves

Fecha de verificación: 2026-12-07 16:37

## Objetivo

Configurar la fuente operacional independiente en SQL Server con el script generado desde Odoo, identificar atributos, tipos y claves de negocio de los CSV sin modificarlos, y documentar los atributos que relacionan la información entre sistemas.

## B. Fuente operacional en SQL Server

- Base independiente: SC360_Operacional en localhost (creada con sql/operacional/01_crear_base.sql).
- Script ejecutado: fuentes/generados/ventas_sqlserver.sql, sin modificaciones (SHA256 verificado antes de ejecutar). Modo: Archivo original ejecutado directamente con sqlcmd.
- No se ejecutó el script alternativo de PostgreSQL ni se modificó la base interna de Odoo.
- Verificación reproducible: pwsh scripts/03_sqlserver_operacional.ps1 (consultas en sql/operacional/02_verificar_operacional.sql).

| Control                                                   | Resultado               |     | --- | --- |
| Registros en dbo.ventas                                   | 2000                    |     |     |     |
| Registros en dbo.detalle_ventas                           | 6000                    |     |     |     |
| Claves primarias                                          | 2                       |     |     |     |
| Claves foráneas (detalle_ventas -> ventas)                | 1                       |     |     |     |
| Restricciones CHECK (cantidad > 0, descuento entre 0 y 1) | 2                       |     |     |     |
| Detalles sin venta                                        | 0                       |     |     |     |
| Ventas sin detalle                                        | 0                       |     |     |     |
| Rango de fechas                                           | 2025-12-01 a 2026-11-30 |     |     |     |

Estructura:

| Tabla          | Columna         | Tipo          | AdmiteNulos | Clave |     | --- | --- | --- | --- | --- |
| ventas         | id_venta        | varchar(20)   | NO          | PK    |     |     |     |     |     |     |
| ventas         | id_cliente      | varchar(12)   | NO          |       |     |     |     |     |     |     |
| ventas         | id_sucursal     | varchar(12)   | NO          |       |     |     |     |     |     |     |
| ventas         | fecha           | date          | NO          |       |     |     |     |     |     |     |
| detalle_ventas | id_detalle      | varchar(20)   | NO          | PK    |     |     |     |     |     |     |
| detalle_ventas | id_venta        | varchar(20)   | NO          | FK    |     |     |     |     |     |     |
| detalle_ventas | id_producto     | varchar(12)   | NO          |       |     |     |     |     |     |     |
| detalle_ventas | cantidad        | int           | NO          |       |     |     |     |     |     |     |
| detalle_ventas | precio_unitario | decimal(12,2) | NO          |       |     |     |     |     |     |     |
| detalle_ventas | descuento       | decimal(5,2)  | NO          |       |     |     |     |     |     |     |
| detalle_ventas | costo_unitario  | decimal(12,2) | NO          |       |     |     |     |     |     |     |

La relación local es detalle_ventas.id_venta -> ventas.id_venta (clave foránea). id_cliente, id_sucursal e id_producto no tienen clave foránea local porque referencian los maestros que viven en Odoo; su correspondencia se verifica más abajo.

Disponibilidad para SSIS: Autenticación de Windows con el login DESKTOP-UQ76KUM\Joel; permiso SELECT sobre ambas tablas: sí. Proveedores OLE DB disponibles: MSOLEDBSQL, MSOLEDBSQL Enumerator, MSOLEDBSQL19, MSOLEDBSQL19 Enumerator, SQLOLEDB, SQLOLEDB Enumerator. Controladores ODBC: ODBC Driver 17 for SQL Server, ODBC Driver 18 for SQL Server.

## C. Archivos CSV

Los originales se leen sin modificarse; su integridad se verifica con pwsh scripts/hash_fuentes.ps1 -Verificar.

Encabezados:

- ventas_historicas.csv: id_venta, id_cliente, id_sucursal, fecha, id_detalle, id_producto, cantidad, precio_unitario, descuento, costo_unitario
- tendencias.csv: id_tendencia, id_producto, fecha, factor_tendencia, justificacion

Claves de negocio:

| Archivo               | Clave                                        | Granularidad                                                            |
| --------------------- | -------------------------------------------- | ----------------------------------------------------------------------- |
| ventas_historicas.csv | id_detalle (línea); id_venta agrupa la venta | Una fila por línea de venta, con los atributos de la cabecera repetidos |
| tendencias.csv        | id_tendencia                                 | Una fila por producto y fecha con su factor de tendencia                |

Perfil por columna (tipo inferido sobre los valores con TRIM):

| Archivo               | Columna          | Tipo             | Vacios | ConEspacios | Distintos | FechasInvalidas | Min        | Max        |     | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| ventas_historicas.csv | id_venta         | texto            | 0      | 0           | 4900      | 0               | -          | -          |     |     |     |     |     |     |     |     |     |     |
| ventas_historicas.csv | id_cliente       | texto            | 0      | 0           | 500       | 0               | -          | -          |     |     |     |     |     |     |     |     |     |     |
| ventas_historicas.csv | id_sucursal      | texto            | 0      | 0           | 4         | 0               | -          | -          |     |     |     |     |     |     |     |     |     |     |
| ventas_historicas.csv | fecha            | fecha yyyy-MM-dd | 0      | 0           | 366       | 75              | 2025-12-01 | 2026-11-30 |     |     |     |     |     |     |     |     |     |     |
| ventas_historicas.csv | id_detalle       | texto            | 0      | 0           | 4900      | 0               | -          | -          |     |     |     |     |     |     |     |     |     |     |
| ventas_historicas.csv | id_producto      | texto            | 0      | 400         | 101       | 0               | -          | -          |     |     |     |     |     |     |     |     |     |     |
| ventas_historicas.csv | cantidad         | entero           | 0      | 0           | 6         | 0               | -2         | 5          |     |     |     |     |     |     |     |     |     |     |
| ventas_historicas.csv | precio_unitario  | decimal          | 0      | 0           | 100       | 0               | 13.61      | 1463.44    |     |     |     |     |     |     |     |     |     |     |
| ventas_historicas.csv | descuento        | decimal          | 0      | 0           | 5         | 0               | 0.00       | 1.50       |     |     |     |     |     |     |     |     |     |     |
| ventas_historicas.csv | costo_unitario   | decimal          | 0      | 0           | 100       | 0               | 8.85       | 951.24     |     |     |     |     |     |     |     |     |     |     |
| tendencias.csv        | id_tendencia     | texto            | 0      | 0           | 48        | 0               | -          | -          |     |     |     |     |     |     |     |     |     |     |
| tendencias.csv        | id_producto      | texto            | 0      | 2           | 38        | 0               | -          | -          |     |     |     |     |     |     |     |     |     |     |
| tendencias.csv        | fecha            | fecha yyyy-MM-dd | 0      | 0           | 30        | 0               | 2026-09-01 | 2026-09-30 |     |     |     |     |     |     |     |     |     |     |
| tendencias.csv        | factor_tendencia | decimal          | 0      | 0           | 5         | 0               | -0.20      | 1.50       |     |     |     |     |     |     |     |     |     |     |
| tendencias.csv        | justificacion    | texto            | 2      | 0           | 1         | 0               | -          | -          |     |     |     |     |     |     |     |     |     |     |

Anomalías detectadas sobre todas las filas, con reglas generales que no dependen de la posición de las filas:

| Archivo               | Regla                                         | Tipo       | Filas | Tratamiento                               |     | --- | --- | --- | --- | --- |
| ventas_historicas.csv | Duplicado por id_detalle (100 copias exactas) | Duplicado  | 100   | Eliminar; conservar la primera ocurrencia |     |     |     |     |     |     |
| ventas_historicas.csv | Campo obligatorio vacío                       | Rechazo    | 0     | Rechazar con motivo                       |     |     |     |     |     |     |
| ventas_historicas.csv | Fecha inexistente o con formato inválido      | Rechazo    | 75    | Rechazar con motivo                       |     |     |     |     |     |     |
| ventas_historicas.csv | Cantidad no entera o no positiva              | Rechazo    | 75    | Rechazar con motivo                       |     |     |     |     |     |     |
| ventas_historicas.csv | Descuento fuera del rango 0 a 1               | Rechazo    | 50    | Rechazar con motivo                       |     |     |     |     |     |     |
| ventas_historicas.csv | Precio o costo no positivo                    | Rechazo    | 0     | Rechazar con motivo                       |     |     |     |     |     |     |
| ventas_historicas.csv | Cliente inexistente en Odoo                   | Rechazo    | 0     | Rechazar con motivo                       |     |     |     |     |     |     |
| ventas_historicas.csv | Producto inexistente en Odoo                  | Rechazo    | 50    | Rechazar con motivo                       |     |     |     |     |     |     |
| ventas_historicas.csv | Sucursal inexistente en Odoo                  | Rechazo    | 0     | Rechazar con motivo                       |     |     |     |     |     |     |
| ventas_historicas.csv | Espacios al inicio o final en identificadores | Corrección | 400   | Corregir con TRIM                         |     |     |     |     |     |     |
| tendencias.csv        | Duplicado por id_tendencia (2 copias exactas) | Duplicado  | 2     | Eliminar; conservar la primera ocurrencia |     |     |     |     |     |     |
| tendencias.csv        | Campo obligatorio vacío                       | Rechazo    | 0     | Rechazar con motivo                       |     |     |     |     |     |     |
| tendencias.csv        | Fecha inexistente o con formato inválido      | Rechazo    | 0     | Rechazar con motivo                       |     |     |     |     |     |     |
| tendencias.csv        | Factor de tendencia fuera del rango -1 a 1    | Rechazo    | 2     | Rechazar con motivo                       |     |     |     |     |     |     |
| tendencias.csv        | Producto inexistente en Odoo                  | Rechazo    | 2     | Rechazar con motivo                       |     |     |     |     |     |     |
| tendencias.csv        | Espacios al inicio o final en identificadores | Corrección | 2     | Corregir con TRIM                         |     |     |     |     |     |     |
| tendencias.csv        | Justificación vacía                           | Corrección | 2     | Imputar 'SIN JUSTIFICACION'               |     |     |     |     |     |     |

Proyección de calidad, que sirve como línea base que el ETL de la Fase 3 debe reproducir. Primero se eliminan los duplicados por clave de negocio, conservando la primera ocurrencia; después se aplican las reglas de rechazo, y los registros corregidos que pasan las validaciones cuentan como válidos:

| Archivo               | Extraidos | Duplicados | Corregidos | Rechazados | Validos |     | --- | --- | --- | --- | --- | --- |
| ventas_historicas.csv | 5000      | 100        | 400        | 250        | 4650    |     |     |     |     |     |     |     |
| tendencias.csv        | 50        | 2          | 4          | 4          | 44      |     |     |     |     |     |     |     |

Decisiones:

- Descuento y factor de tendencia se expresan como proporción. Un descuento fuera de 0 a 1 o un factor fuera de -1 a 1 no puede reinterpretarse sin ambigüedad (por ejemplo, 1.50 podría ser 150 % o 1,5 %), por lo que se rechaza.
- Una fecha inexistente (por ejemplo 2026-02-31) no se puede inferir: se rechaza.
- Los identificadores con espacios se corrigen con TRIM y luego se validan contra los maestros.
- Justificación vacía en tendencias: el factor, el producto y la fecha son válidos y la justificación es descriptiva, sin intervenir en cálculos; se imputa 'SIN JUSTIFICACION' y se contabiliza como registro corregido.

## D. Correspondencia entre fuentes

| Concepto       | Odoo 16 (API)                                                  | SQL Server operacional          | ventas_historicas.csv    | tendencias.csv                                                    | Destino en el DW                                        |
| -------------- | -------------------------------------------------------------- | ------------------------------- | ------------------------ | ----------------------------------------------------------------- | ------------------------------------------------------- |
| Cliente        | clientes.id_cliente                                            | ventas.id_cliente               | id_cliente               | -                                                                 | Dim_Cliente.id_cliente                                  |
| Producto       | productos.id_producto                                          | detalle_ventas.id_producto      | id_producto (TRIM)       | id_producto (TRIM)                                                | Dim_Producto.id_producto                                |
| Categoría      | categorias.id_categoria, productos.id_categoria                | -                               | -                        | -                                                                 | Atributo de Dim_Producto                                |
| Sucursal       | sucursales.id_sucursal                                         | ventas.id_sucursal              | id_sucursal              | -                                                                 | Dim_Sucursal.id_sucursal                                |
| Venta          | ventas.id_venta                                                | ventas.id_venta                 | id_venta                 | -                                                                 | Fact_Ventas.id_venta_origen                             |
| Línea de venta | detalles.id_detalle                                            | detalle_ventas.id_detalle       | id_detalle               | -                                                                 | Fact_Ventas: sistema_origen + id_detalle_origen (única) |
| Fecha          | ventas.fecha                                                   | ventas.fecha (date)             | fecha (texto yyyy-MM-dd) | fecha                                                             | Dim_Fecha                                               |
| Medidas        | detalles: cantidad, precio_unitario, descuento, costo_unitario | detalle_ventas: mismas columnas | mismas columnas          | -                                                                 | Fact_Ventas                                             |
| Inventario     | inventario: id_producto + id_sucursal, stock                   | -                               | -                        | -                                                                 | Inventario por producto y sucursal                      |
| Tendencia      | -                                                              | -                               | -                        | id_tendencia, id_producto, fecha, factor_tendencia, justificacion | Estructura independiente por producto y fecha           |

Sistemas de origen definidos para el DW: ODOO, SQLSERVER y CSV.

Verificación de la correspondencia contra los maestros de Odoo:

| Concepto | Fuente                                   | Distintos | SinCorrespondencia | Ejemplos | Estado               |     | --- | --- | --- | --- | --- | --- |
| Cliente  | SQL Server ventas.id_cliente             | 500       | 0                  |          | OK                   |     |     |     |     |     |     |     |
| Cliente  | CSV ventas_historicas.id_cliente         | 500       | 0                  |          | OK                   |     |     |     |     |     |     |     |
| Sucursal | SQL Server ventas.id_sucursal            | 4         | 0                  |          | OK                   |     |     |     |     |     |     |     |
| Sucursal | CSV ventas_historicas.id_sucursal        | 4         | 0                  |          | OK                   |     |     |     |     |     |     |     |
| Producto | SQL Server detalle_ventas.id_producto    | 100       | 0                  |          | OK                   |     |     |     |     |     |     |     |
| Producto | CSV ventas_historicas.id_producto (TRIM) | 101       | 1                  | P999     | Se rechaza en el ETL |     |     |     |     |     |     |     |
| Producto | CSV tendencias.id_producto (TRIM)        | 38        | 1                  | P999     | Se rechaza en el ETL |     |     |     |     |     |     |     |

Identificadores de venta y detalle por sistema:

| Sistema    | PrefijoVenta | PrefijoDetalle | VentasDistintas | Lineas |     | --- | --- | --- | --- | --- |
| Odoo       | OV           | OD             | 3000            | 9000   |     |     |     |     |     |     |
| SQL Server | SV           | SD             | 2000            | 6000   |     |     |     |     |     |     |
| CSV        | HV           | HD             | 4900            | 5000   |     |     |     |     |     |     |

Identificadores compartidos entre sistemas:

| Sistemas          | IdVentaCompartidos | IdDetalleCompartidos |     | --- | --- | --- |
| Odoo / SQL Server | 0                  | 0                    |     |     |     |     |
| Odoo / CSV        | 0                  | 0                    |     |     |     |     |
| SQL Server / CSV  | 0                  | 0                    |     |     |     |     |

Aunque los prefijos distinguen los sistemas, la unicidad en el DW no depende de ellos: la clave de negocio de Fact_Ventas es la combinación del sistema de origen y el identificador original del detalle, tal como exige el enunciado.

Consistencia de precio y costo con el catálogo de Odoo:

| Fuente                    | LineasEvaluadas | PrecioDistinto | CostoDistinto | Estado |     | --- | --- | --- | --- | --- |
| Odoo detalles             | 9000            | 0              | 0             | OK     |     |     |     |     |     |     |
| SQL Server detalle_ventas | 6000            | 0              | 0             | OK     |     |     |     |     |     |     |
| CSV ventas_historicas     | 4950            | 0              | 0             | OK     |     |     |     |     |     |     |

## Evidencias

- evidencias/fase2/sqlserver_operacional.txt
- evidencias/fase2/perfil_fuentes.txt

## Criterios de cierre

- [x] Base operacional independiente creada y cargada con el script generado, sin modificarlo
- [x] Tablas, claves primarias, relación local y registros verificados; acceso disponible para SSIS
- [x] CSV perfilados: atributos, tipos, claves de negocio y anomalías, con los originales intactos
- [x] Matriz de correspondencia documentada y verificada contra los maestros de Odoo
- [x] Línea base de calidad definida para el ETL
