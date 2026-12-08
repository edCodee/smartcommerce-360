# Fase 4 - Data Warehouse dimensional (SC360_DW)

Fecha de verificación: 2026-12-08 02:20

## Objetivo

Diseñar e implementar en SQL Server un Data Warehouse con modelo dimensional: dimensiones con claves sustitutas que conservan los identificadores originales, una tabla de hechos de ventas a nivel de línea individual con sistema de origen, importes y margen, y estructuras independientes para tendencias e inventario.

## Modelo estrella

```mermaid
erDiagram
    Dim_Fecha ||--o{ Fact_Ventas : "sk_fecha"
    Dim_Cliente ||--o{ Fact_Ventas : "sk_cliente"
    Dim_Producto ||--o{ Fact_Ventas : "sk_producto"
    Dim_Sucursal ||--o{ Fact_Ventas : "sk_sucursal"
    Dim_Producto ||--o{ Fact_Tendencias : "sk_producto"
    Dim_Fecha ||--o{ Fact_Tendencias : "sk_fecha"
    Dim_Producto ||--o{ Fact_Inventario : "sk_producto"
    Dim_Sucursal ||--o{ Fact_Inventario : "sk_sucursal"
    Fact_Ventas {
        bigint sk_venta_linea PK
        int sk_fecha FK
        int sk_cliente FK
        int sk_producto FK
        int sk_sucursal FK
        varchar sistema_origen "UQ con id_detalle_origen"
        varchar id_venta_origen
        varchar id_detalle_origen
        int cantidad
        decimal precio_unitario
        decimal descuento "0 a 1"
        decimal costo_unitario
        decimal total_bruto "calculada"
        decimal total_neto "calculada"
        decimal costo_total "calculada"
        decimal margen_comercial "calculada"
    }
    Dim_Cliente {
        int sk_cliente PK
        varchar id_cliente "UQ, clave de negocio"
        nvarchar nombre
        int edad
        nvarchar ciudad
        varchar rango_edad "calculada"
    }
    Dim_Producto {
        int sk_producto PK
        varchar id_producto "UQ, clave de negocio"
        nvarchar nombre
        varchar id_categoria
        nvarchar nombre_categoria
        decimal precio_lista
        decimal costo_lista
    }
    Dim_Sucursal {
        int sk_sucursal PK
        varchar id_sucursal "UQ, clave de negocio"
        nvarchar nombre
        nvarchar ciudad
    }
    Dim_Fecha {
        int sk_fecha PK "AAAAMMDD"
        date fecha "UQ"
        smallint anio
        tinyint mes
        nvarchar nombre_mes
    }
    Fact_Tendencias {
        int sk_tendencia PK
        varchar id_tendencia "UQ"
        int sk_producto FK
        int sk_fecha FK
        decimal factor_tendencia "-1 a 1"
    }
    Fact_Inventario {
        int sk_producto PK
        int sk_sucursal PK
        int stock
    }
```

## Decisiones de diseño

| Decisión                                                          | Justificación                                                                                                                                                                          |
| ----------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Granularidad de Fact_Ventas: una línea de venta                   | Es la granularidad que exige el enunciado y la más fina disponible en las tres fuentes; permite agregar por venta, cliente, producto, sucursal y fecha sin perder detalle              |
| Clave de negocio única sistema_origen + id_detalle_origen         | Distingue líneas de distintos sistemas aunque compartieran identificador; la restricción UNIQUE impide duplicados aunque el ETL se reejecute                                           |
| Claves sustitutas IDENTITY y clave de negocio original con UNIQUE | Desacoplan el DW de los códigos de origen y conservan la trazabilidad exigida                                                                                                          |
| Dim_Fecha con clave AAAAMMDD                                      | Estándar en DW: legible, ordenable y coherente con la fecha (restricción CHECK); calendario continuo con nombres en español                                                            |
| Categoría incorporada en Dim_Producto                             | Lo permite el enunciado; evita un copo de nieve y simplifica los filtros por categoría en Power BI                                                                                     |
| SCD tipo 1 con hash_atributos                                     | El requerimiento no pide historial de atributos; se sobrescriben y el hash permite detectar cambios en la carga incremental sin comparar columna por columna                           |
| Medidas como columnas calculadas persistidas                      | Las fórmulas del enunciado se definen una sola vez en el motor; ningún consumidor (SSIS, Power BI, API, Python) puede calcularlas distinto                                             |
| Descuento como proporción de 0 a 1                                | Lo exige el enunciado; lo garantiza una restricción CHECK                                                                                                                              |
| total_neto y margen con 4 decimales                               | Evita acumular redondeos al sumar miles de líneas; los reportes redondean al mostrar                                                                                                   |
| precio_unitario y costo_unitario en el hecho                      | Son los valores aplicados en la transacción; precio_lista y costo_lista de Dim_Producto son el catálogo vigente                                                                        |
| Fact_Tendencias y Fact_Inventario separados                       | Tienen otra granularidad (producto-fecha y producto-sucursal); se relacionan solo mediante dimensiones compartidas y nunca se unen con Fact_Ventas, por lo que no se duplican importes |
| Miembros desconocidos (-1) en cliente, producto y sucursal        | Mantienen la integridad referencial ante referencias no resueltas; el ETL valida que ningún hecho los use. Dim_Fecha no lo tiene para conservar un calendario continuo                 |
| Esquema ctl                                                       | Trazabilidad del ETL: ejecuciones, conteos por fuente (cargados = insertados + actualizados), rechazos de integridad y marcas de agua para la carga incremental                        |
| Índices por clave foránea con columnas incluidas                  | Aceleran las agregaciones de los procedimientos almacenados, Power BI y la API                                                                                                         |

## Estructura implementada

| Tabla              | Registros | PK  | FK  | UQ  | CHECK |     | --- | --- | --- | --- | --- | --- |
| dw.Dim_Cliente     | 1         | 1   | 0   | 1   | 0     |     |     |     |     |     |     |     |
| dw.Dim_Fecha       | 1095      | 1   | 0   | 1   | 1     |     |     |     |     |     |     |     |
| dw.Dim_Producto    | 1         | 1   | 0   | 1   | 0     |     |     |     |     |     |     |     |
| dw.Dim_Sucursal    | 1         | 1   | 0   | 1   | 0     |     |     |     |     |     |     |     |
| dw.Fact_Inventario | 0         | 1   | 3   | 0   | 1     |     |     |     |     |     |     |     |
| dw.Fact_Tendencias | 0         | 1   | 3   | 1   | 1     |     |     |     |     |     |     |     |
| dw.Fact_Ventas     | 0         | 1   | 5   | 1   | 5     |     |     |     |     |     |     |     |
| ctl.Control_Carga  | 0         | 1   | 1   | 0   | 0     |     |     |     |     |     |     |     |
| ctl.Ejecucion_ETL  | 0         | 1   | 0   | 0   | 2     |     |     |     |     |     |     |     |
| ctl.Marca_Agua     | 0         | 1   | 0   | 0   | 0     |     |     |     |     |     |     |     |
| ctl.Rechazos_DW    | 0         | 1   | 1   | 0   | 0     |     |     |     |     |     |     |     |

Calendario: 1095 fechas continuas, de 2025-01-01 a 2027-12-31; las fuentes van de 2025-12-01 a 2026-11-30.

Los hechos se encuentran vacíos al cerrar esta fase: los carga SSIS en la Fase 5. Valores esperados tras la carga (línea base de las fases anteriores): Fact_Ventas 19.650 líneas (9.000 Odoo + 6.000 SQL Server + 4.650 CSV), 9.650 ventas distintas, 500 clientes con compras, 100 productos, 4 sucursales, 44 tendencias y 400 registros de inventario.

## Verificaciones

| Prueba                                                                 | Esperado              | Obtenido              | Estado |     | --- | --- | --- | --- |
| Tablas del modelo y de control presentes                               | 11                    | 11                    | OK     |     |     |     |     |     |
| dw.Fact_Ventas: claves foráneas (dimensiones + ejecución)              | 5                     | 5                     | OK     |     |     |     |     |     |
| dw.Fact_Tendencias: claves foráneas (dimensiones + ejecución)          | 3                     | 3                     | OK     |     |     |     |     |     |
| dw.Fact_Inventario: claves foráneas (dimensiones + ejecución)          | 3                     | 3                     | OK     |     |     |     |     |     |
| Fact_Ventas: clave de negocio única sistema_origen + id_detalle_origen | UQ_Fact_Ventas_origen | UQ_Fact_Ventas_origen | OK     |     |     |     |     |     |
| Fact_Ventas: medidas calculadas (bruto, neto, costo, margen)           | 4                     | 4                     | OK     |     |     |     |     |     |
| Dimensiones con clave sustituta IDENTITY                               | 3                     | 3                     | OK     |     |     |     |     |     |
| Dim_Fecha continua (filas = días del rango)                            | 1095                  | 1095                  | OK     |     |     |     |     |     |
| Dim_Fecha cubre la fecha mínima de las fuentes (2025-12-01)            | SI                    | SI                    | OK     |     |     |     |     |     |
| Dim_Fecha cubre la fecha máxima de las fuentes (2026-11-30)            | SI                    | SI                    | OK     |     |     |     |     |     |
| Miembros desconocidos (cliente, producto, sucursal)                    | 3                     | 3                     | OK     |     |     |     |     |     |
| Total bruto = cantidad x precio (2 x 100.00)                           | 200.00                | 200.00                | OK     |     |     |     |     |     |
| Total neto = bruto x (1 - descuento) (200.00 x 0.85)                   | 170.0000              | 170.0000              | OK     |     |     |     |     |     |
| Costo total = cantidad x costo (2 x 65.00)                             | 130.00                | 130.00                | OK     |     |     |     |     |     |
| Margen = total neto - costo total (170 - 130)                          | 40.0000               | 40.0000               | OK     |     |     |     |     |     |
| Mismo id_detalle desde otro sistema de origen                          | aceptado              | aceptado              | OK     |     |     |     |     |     |
| Línea duplicada (mismo sistema e id_detalle)                           | rechazado             | rechazado             | OK     |     |     |     |     |     |
| Descuento fuera de 0 a 1 (1.50)                                        | rechazado             | rechazado             | OK     |     |     |     |     |     |
| Cantidad no positiva (0)                                               | rechazado             | rechazado             | OK     |     |     |     |     |     |
| Sistema de origen no permitido (OTRO)                                  | rechazado             | rechazado             | OK     |     |     |     |     |     |
| Cliente inexistente (clave foránea)                                    | rechazado             | rechazado             | OK     |     |     |     |     |     |
| Fecha inexistente en Dim_Fecha (clave foránea)                         | rechazado             | rechazado             | OK     |     |     |     |     |     |
| Clave de negocio duplicada en Dim_Cliente                              | rechazado             | rechazado             | OK     |     |     |     |     |     |
| Factor de tendencia fuera de -1 a 1 (1.50)                             | rechazado             | rechazado             | OK     |     |     |     |     |     |
| Inventario duplicado por producto y sucursal                           | rechazado             | rechazado             | OK     |     |     |     |     |     |
| Clave de Dim_Fecha incoherente con la fecha                            | rechazado             | rechazado             | OK     |     |     |     |     |     |
| Sin datos de prueba después del ROLLBACK                               | 0                     | 0                     | OK     |     |     |     |     |     |

Las pruebas de integridad se ejecutan dentro de una transacción revertida (sql/dw/08_pruebas_integridad.sql), por lo que no dejan datos y restauran los contadores IDENTITY.

## Diccionario de datos (esquema dw)

| Tabla              | Columna             | Tipo          | Nulos | Origen    | Definicion                                                                                                                                               |                     | ---                     | ---                 | ---                  | --- | --- | --- |
| dw.Dim_Cliente     | sk_cliente          | int           | NO    | IDENTITY  |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Cliente     | id_cliente          | varchar(12)   | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Cliente     | nombre              | nvarchar(100) | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Cliente     | edad                | int           | SI    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Cliente     | ciudad              | nvarchar(50)  | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Cliente     | rango_edad          | varchar(11)   | NO    | CALCULADA | `(case when [edad] IS NULL then 'DESCONOCIDO' when [edad]<(30) then '18-29' when [edad]<(45) then '30-44' when [edad]<(60) then '45-59' else '60+' end)` |                     |                         |                     |                      |     |     |     |
| dw.Dim_Cliente     | hash_atributos      | binary(32)    | SI    | CALCULADA | `(CONVERT([binary](32),hashbytes('SHA2_256',concat([nombre],N'                                                                                           | ',[edad],N'         | ',[ciudad]))))`         |                     |                      |     |     |     |
| dw.Dim_Cliente     | fecha_insercion     | datetime2     | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Cliente     | fecha_actualizacion | datetime2     | SI    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Fecha       | sk_fecha            | int           | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Fecha       | fecha               | date          | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Fecha       | anio                | smallint      | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Fecha       | semestre            | tinyint       | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Fecha       | trimestre           | tinyint       | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Fecha       | mes                 | tinyint       | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Fecha       | nombre_mes          | nvarchar(12)  | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Fecha       | nombre_mes_corto    | nvarchar(3)   | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Fecha       | etiqueta_mes        | nvarchar(10)  | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Fecha       | anio_mes            | char(7)       | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Fecha       | dia                 | tinyint       | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Fecha       | dia_semana          | tinyint       | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Fecha       | nombre_dia          | nvarchar(10)  | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Fecha       | semana_iso          | tinyint       | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Fecha       | es_fin_de_semana    | bit           | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Producto    | sk_producto         | int           | NO    | IDENTITY  |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Producto    | id_producto         | varchar(12)   | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Producto    | nombre              | nvarchar(100) | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Producto    | id_categoria        | varchar(12)   | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Producto    | nombre_categoria    | nvarchar(60)  | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Producto    | precio_lista        | decimal(12,2) | SI    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Producto    | costo_lista         | decimal(12,2) | SI    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Producto    | hash_atributos      | binary(32)    | SI    | CALCULADA | `(CONVERT([binary](32),hashbytes('SHA2_256',concat([nombre],N'                                                                                           | ',[id_categoria],N' | ',[nombre_categoria],N' | ',[precio_lista],N' | ',[costo_lista]))))` |     |     |     |
| dw.Dim_Producto    | fecha_insercion     | datetime2     | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Producto    | fecha_actualizacion | datetime2     | SI    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Sucursal    | sk_sucursal         | int           | NO    | IDENTITY  |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Sucursal    | id_sucursal         | varchar(12)   | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Sucursal    | nombre              | nvarchar(60)  | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Sucursal    | ciudad              | nvarchar(50)  | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Sucursal    | hash_atributos      | binary(32)    | SI    | CALCULADA | `(CONVERT([binary](32),hashbytes('SHA2_256',concat([nombre],N'                                                                                           | ',[ciudad]))))`     |                         |                     |                      |     |     |     |
| dw.Dim_Sucursal    | fecha_insercion     | datetime2     | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Dim_Sucursal    | fecha_actualizacion | datetime2     | SI    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Inventario | sk_producto         | int           | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Inventario | sk_sucursal         | int           | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Inventario | stock               | int           | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Inventario | id_ejecucion_carga  | int           | SI    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Inventario | fecha_insercion     | datetime2     | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Inventario | fecha_actualizacion | datetime2     | SI    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Tendencias | sk_tendencia        | int           | NO    | IDENTITY  |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Tendencias | id_tendencia        | varchar(12)   | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Tendencias | sk_producto         | int           | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Tendencias | sk_fecha            | int           | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Tendencias | factor_tendencia    | decimal(6,4)  | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Tendencias | justificacion       | nvarchar(200) | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Tendencias | id_ejecucion_carga  | int           | SI    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Tendencias | fecha_insercion     | datetime2     | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Tendencias | fecha_actualizacion | datetime2     | SI    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Ventas     | sk_venta_linea      | bigint        | NO    | IDENTITY  |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Ventas     | sk_fecha            | int           | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Ventas     | sk_cliente          | int           | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Ventas     | sk_producto         | int           | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Ventas     | sk_sucursal         | int           | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Ventas     | sistema_origen      | varchar(10)   | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Ventas     | id_venta_origen     | varchar(20)   | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Ventas     | id_detalle_origen   | varchar(20)   | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Ventas     | cantidad            | int           | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Ventas     | precio_unitario     | decimal(12,2) | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Ventas     | descuento           | decimal(5,4)  | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Ventas     | costo_unitario      | decimal(12,2) | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Ventas     | total_bruto         | decimal(18,2) | SI    | CALCULADA | `(CONVERT([decimal](18,2),[cantidad]*[precio_unitario]))`                                                                                                |                     |                         |                     |                      |     |     |     |
| dw.Fact_Ventas     | total_neto          | decimal(18,4) | SI    | CALCULADA | `(CONVERT([decimal](18,4),([cantidad]*[precio_unitario])*((1)-[descuento])))`                                                                            |                     |                         |                     |                      |     |     |     |
| dw.Fact_Ventas     | costo_total         | decimal(18,2) | SI    | CALCULADA | `(CONVERT([decimal](18,2),[cantidad]*[costo_unitario]))`                                                                                                 |                     |                         |                     |                      |     |     |     |
| dw.Fact_Ventas     | margen_comercial    | decimal(18,4) | SI    | CALCULADA | `(CONVERT([decimal](18,4),([cantidad]*[precio_unitario])*((1)-[descuento])-[cantidad]*[costo_unitario]))`                                                |                     |                         |                     |                      |     |     |     |
| dw.Fact_Ventas     | id_ejecucion_carga  | int           | SI    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Ventas     | fecha_insercion     | datetime2     | NO    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |
| dw.Fact_Ventas     | fecha_actualizacion | datetime2     | SI    |           |                                                                                                                                                          |                     |                         |                     |                      |     |     |     |

## Reproducción

- pwsh scripts/07_data_warehouse.ps1 (crea o completa el DW y lo verifica)
- pwsh scripts/07_data_warehouse.ps1 -Recrear (lo reconstruye desde cero)
- Scripts SQL en sql/dw, del 01 al 08; 07_verificar_dw.sql sirve para revisar el DW desde SSMS

## Evidencias

- evidencias/fase4/data_warehouse.txt

## Criterios de cierre

- [x] Dim_Cliente, Dim_Producto (con categoría), Dim_Sucursal y Dim_Fecha con claves sustitutas e identificadores originales
- [x] Fact_Ventas con granularidad de línea, claves de dimensiones, identificadores de venta y detalle, sistema de origen, cantidad, precio, costo aplicado, descuento, total neto y margen
- [x] Clave de negocio única sistema de origen + identificador del detalle; descuento de 0 a 1
- [x] Fórmulas de total bruto, total neto, costo total y margen verificadas
- [x] Tendencias en estructura independiente por producto y fecha; inventario por producto y sucursal
- [x] Integridad referencial y restricciones verificadas
