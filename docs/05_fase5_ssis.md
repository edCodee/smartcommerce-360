# Fase 5 - SSIS: integración, calidad de datos y carga incremental

Fecha de verificación: 2026-12-08 02:52

## Objetivo

Conectar con la fuente operacional de SQL Server, consumir las tablas intermedias generadas por KNIME, homologar estructuras y tipos, integrar la información de Odoo, SQL Server y CSV, validar las relaciones entre clientes, productos, sucursales, ventas y detalles, cargar las dimensiones y hechos del Data Warehouse, registrar el control de calidad por fuente y demostrar la carga inicial e incremental sin duplicados.

## Arquitectura de la integración

```mermaid
flowchart LR
    O[(Odoo 16 API)] --> K[KNIME]
    C[/CSV históricos/] --> K
    K --> S[(SC360_Staging)]
    OP[(SC360_Operacional)] --> DF[SSIS: flujo de datos]
    DF --> L[(etl.ventas_sqlserver)]
    S --> P[SSIS: tareas Execute SQL<br/>procedimientos etl]
    L --> P
    P --> DW[(SC360_DW: dw)]
    P --> CTL[(SC360_DW: ctl)]
```

Decisión: SSIS orquesta el proceso y realiza la extracción de la fuente operacional con un flujo de datos; la integración (homologación, validación y carga incremental) se ejecuta en el motor del DW mediante procedimientos del esquema etl.

| Criterio          | Integración en el motor (elegido)                   | Transformaciones fila a fila en el flujo de datos |
| ----------------- | --------------------------------------------------- | ------------------------------------------------- |
| Transaccionalidad | Cada carga es atómica (BEGIN/COMMIT con XACT_ABORT) | Requiere transacciones distribuidas               |
| Rendimiento       | Operaciones sobre conjuntos completos               | Búsquedas y conversiones fila a fila              |
| Verificabilidad   | Mismas reglas probadas desde SQL y desde SSIS       | Lógica dispersa en componentes del diseñador      |
| Mantenimiento     | Reglas versionadas como scripts SQL                 | Reglas dentro del XML del paquete                 |

## Paquete ssis/SC360_SSIS/SC360_Carga_DW.dtsx

| #   | Tarea                          | Tipo                  | Función                                                                                                                                         |
| --- | ------------------------------ | --------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| 1   | Iniciar ejecución              | Execute SQL           | etl.usp_iniciar_ejecucion: abre la ejecución (INICIAL si el DW está vacío, INCREMENTAL si no) y vacía el aterrizaje                             |
| 2   | Extraer ventas SQL Server      | Data Flow             | Origen OLE DB (CM_Operacional, consulta sql/ssis/01_fuente_operacional.sql) hacia Destino OLE DB con carga rápida (CM_DW, etl.ventas_sqlserver) |
| 3   | Cargar dimensiones             | Execute SQL           | etl.usp_cargar_dimensiones: MERGE de Dim_Cliente, Dim_Producto (con categoría) y Dim_Sucursal                                                   |
| 4   | Cargar Fact_Ventas             | Execute SQL           | etl.usp_cargar_ventas: integra las tres fuentes, homologa, valida relaciones y carga incremental                                                |
| 5   | Cargar tendencias e inventario | Execute SQL           | etl.usp_cargar_tendencias_inventario: Fact_Tendencias y Fact_Inventario                                                                         |
| 6   | Finalizar ejecución            | Execute SQL           | etl.usp_finalizar_ejecucion: marca la ejecución como EXITOSA con su resumen                                                                     |
| -   | Registrar ejecución fallida    | Execute SQL (OnError) | Manejador de errores: marca la ejecución como FALLIDA                                                                                           |

Conexiones: CM_Operacional y CM_DW, con Microsoft OLE DB Driver 19 for SQL Server y autenticación de Windows. ProtectionLevel DontSaveSensitive: el paquete no guarda credenciales.

![Flujo de control del paquete](../evidencias/fase5/paquete_ssis.png)

![Flujo de datos](../evidencias/fase5/flujo_datos_ssis.png)

## Homologación de estructuras y tipos

| Atributo                | Odoo (staging)                  | SQL Server operacional                 | CSV (staging)                   | Data Warehouse            |
| ----------------------- | ------------------------------- | -------------------------------------- | ------------------------------- | ------------------------- |
| Identificadores         | varchar, normalizados por KNIME | varchar; LTRIM/RTRIM en la integración | varchar, normalizados por KNIME | varchar, clave de negocio |
| Fecha                   | date (cabecera de la venta)     | date (cabecera, LEFT JOIN)             | date                            | sk_fecha (Dim_Fecha)      |
| Cantidad                | int                             | int                                    | int                             | int mayor que 0           |
| Precio y costo unitario | decimal(12,2)                   | decimal(12,2)                          | decimal(12,2)                   | decimal(12,2)             |
| Descuento               | decimal(5,4)                    | decimal(5,2) convertido a decimal(5,4) | decimal(5,4)                    | decimal(5,4), de 0 a 1    |
| Sistema de origen       | ODOO                            | SQLSERVER                              | CSV                             | sistema_origen (CHECK)    |

## Validación de relaciones

Cada línea se resuelve contra las dimensiones; las que no pueden integrarse se registran en ctl.Rechazos_DW con su motivo: identificador de venta o detalle vacío, detalle sin venta (cabecera inexistente), cantidad no positiva, descuento fuera de 0 a 1, precio o costo inválido, cliente, producto o sucursal inexistente y fecha fuera de Dim_Fecha. Los duplicados por sistema de origen e identificador de detalle se descartan conservando la primera ocurrencia.

## Carga inicial e incremental

- Dimensiones: MERGE por clave de negocio; se actualiza solo si cambia hash_atributos (SCD tipo 1).
- Hechos: comparación de claves sistema_origen + id_detalle_origen; se insertan las líneas nuevas, se actualizan las que cambiaron y el resto queda sin cambios. La restricción UNIQUE del DW impide duplicados aunque el proceso se reejecute.
- Tendencias por id_tendencia e inventario por producto y sucursal, con el mismo criterio.

Ejecuciones del paquete:

| Id  | Proceso        | Tipo        | Estado  | Inicio              | VentasInsertadas | VentasActualizadas | VentasSinCambios |     | --- | --- | --- | --- | --- | --- | --- | --- |
| 3   | SC360_Carga_DW | INICIAL     | EXITOSA | 2026-12-08 02:39:13 | 19650            | 0                  | 0                |     |     |     |     |     |     |     |     |     |
| 4   | SC360_Carga_DW | INCREMENTAL | EXITOSA | 2026-12-08 02:39:14 | 0                | 0                  | 19650            |     |     |     |     |     |     |     |     |     |
| 5   | SC360_Carga_DW | INCREMENTAL | EXITOSA | 2026-12-08 02:42:25 | 0                | 0                  | 19650            |     |     |     |     |     |     |     |     |     |
| 6   | SC360_Carga_DW | INCREMENTAL | EXITOSA | 2026-12-08 02:46:53 | 0                | 0                  | 19650            |     |     |     |     |     |     |     |     |     |
| 7   | SC360_Carga_DW | INCREMENTAL | EXITOSA | 2026-12-08 02:47:39 | 0                | 0                  | 19650            |     |     |     |     |     |     |     |     |     |
| 8   | SC360_Carga_DW | INCREMENTAL | EXITOSA | 2026-12-08 02:49:56 | 0                | 0                  | 19650            |     |     |     |     |     |     |     |     |     |
| 9   | SC360_Carga_DW | INCREMENTAL | EXITOSA | 2026-12-08 02:52:31 | 0                | 0                  | 19650            |     |     |     |     |     |     |     |     |     |

## Control de calidad por fuente (carga inicial con SSIS)

| Fuente    | Destino            | Extraidos | Duplicados | Corregidos | Rechazados | Validos | Insertados | Actualizados | SinCambios | Cargados |     | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| ODOO      | dw.Dim_Cliente     | 500       | 0          | 0          | 0          | 500     | 500        | 0            | 0          | 500      |     |     |     |     |     |     |     |     |     |     |     |     |
| ODOO      | dw.Dim_Producto    | 100       | 0          | 0          | 0          | 100     | 100        | 0            | 0          | 100      |     |     |     |     |     |     |     |     |     |     |     |     |
| ODOO      | dw.Dim_Sucursal    | 4         | 0          | 0          | 0          | 4       | 4          | 0            | 0          | 4        |     |     |     |     |     |     |     |     |     |     |     |     |
| ODOO      | dw.Fact_Inventario | 400       | 0          | 0          | 0          | 400     | 400        | 0            | 0          | 400      |     |     |     |     |     |     |     |     |     |     |     |     |
| CSV       | dw.Fact_Tendencias | 50        | 2          | 4          | 4          | 44      | 44         | 0            | 0          | 44       |     |     |     |     |     |     |     |     |     |     |     |     |
| CSV       | dw.Fact_Ventas     | 5000      | 100        | 400        | 250        | 4650    | 4650       | 0            | 0          | 4650     |     |     |     |     |     |     |     |     |     |     |     |     |
| ODOO      | dw.Fact_Ventas     | 9000      | 0          | 0          | 0          | 9000    | 9000       | 0            | 0          | 9000     |     |     |     |     |     |     |     |     |     |     |     |     |
| SQLSERVER | dw.Fact_Ventas     | 6000      | 0          | 0          | 0          | 6000    | 6000       | 0            | 0          | 6000     |     |     |     |     |     |     |     |     |     |     |     |     |

Para el CSV se integran los conteos registrados por KNIME (extracción, duplicados, correcciones y rechazos) con los del DW; los registros corregidos que superan las validaciones se cuentan como válidos. En todas las filas se cumple extraídos = válidos + rechazados + duplicados y válidos = insertados + actualizados + sin cambios.

## Estado del Data Warehouse

| Tabla                    | Registros |     | --- | --- |
| dw.Fact_Ventas           | 19650     |     |     |     |
| Ventas distintas         | 9650      |     |     |     |
| dw.Dim_Cliente (sin -1)  | 500       |     |     |     |
| dw.Dim_Producto (sin -1) | 100       |     |     |     |
| dw.Dim_Sucursal (sin -1) | 4         |     |     |     |
| dw.Fact_Tendencias       | 44        |     |     |     |
| dw.Fact_Inventario       | 400       |     |     |     |

## Verificación de la última ejecución

| Prueba                                                                                | Esperado       | Obtenido       | Estado |     | --- | --- | --- | --- |
| Validación del paquete con dtexec (código de salida)                                  | 0              | 0              | OK     |     |     |     |     |     |
| Ejecución 1: código de salida de dtexec                                               | 0              | 0              | OK     |     |     |     |     |     |
| Ejecución 1: registrada por el paquete SSIS                                           | SC360_Carga_DW | SC360_Carga_DW | OK     |     |     |     |     |     |
| Ejecución 1: estado                                                                   | EXITOSA        | EXITOSA        | OK     |     |     |     |     |     |
| Ejecución 1 (INCREMENTAL): Fact_Ventas ODOO = detalles de Odoo en staging             | 9000           | 9000           | OK     |     |     |     |     |     |
| Ejecución 1 (INCREMENTAL): Fact_Ventas SQLSERVER = detalles de la fuente operacional  | 6000           | 6000           | OK     |     |     |     |     |     |
| Ejecución 1 (INCREMENTAL): Fact_Ventas CSV = histórico procesado por KNIME            | 4650           | 4650           | OK     |     |     |     |     |     |
| Ejecución 1 (INCREMENTAL): Fact_Ventas total de líneas                                | 19650          | 19650          | OK     |     |     |     |     |     |
| Ejecución 1 (INCREMENTAL): Sin duplicados por sistema_origen + id_detalle_origen      | 0              | 0              | OK     |     |     |     |     |     |
| Ejecución 1 (INCREMENTAL): Ventas distintas (sistema + id_venta)                      | 9650           | 9650           | OK     |     |     |     |     |     |
| Ejecución 1 (INCREMENTAL): Clientes con compras                                       | 500            | 500            | OK     |     |     |     |     |     |
| Ejecución 1 (INCREMENTAL): Dim_Cliente = clientes de Odoo                             | 500            | 500            | OK     |     |     |     |     |     |
| Ejecución 1 (INCREMENTAL): Dim_Producto = productos de Odoo                           | 100            | 100            | OK     |     |     |     |     |     |
| Ejecución 1 (INCREMENTAL): Dim_Sucursal = sucursales de Odoo                          | 4              | 4              | OK     |     |     |     |     |     |
| Ejecución 1 (INCREMENTAL): Fact_Tendencias = tendencias procesadas                    | 44             | 44             | OK     |     |     |     |     |     |
| Ejecución 1 (INCREMENTAL): Fact_Inventario = inventario de Odoo                       | 400            | 400            | OK     |     |     |     |     |     |
| Ejecución 1 (INCREMENTAL): Hechos con miembro desconocido                             | 0              | 0              | OK     |     |     |     |     |     |
| Ejecución 1 (INCREMENTAL): Ingresos netos del DW = recalculados desde las fuentes     | 39246958.88    | 39246958.88    | OK     |     |     |     |     |     |
| Ejecución 1 (INCREMENTAL): Margen comercial del DW = recalculado desde las fuentes    | 11672936.93    | 11672936.93    | OK     |     |     |     |     |     |
| Ejecución 1 (INCREMENTAL): Última ejecución finalizada                                | EXITOSA        | EXITOSA        | OK     |     |     |     |     |     |
| Ejecución 1 (INCREMENTAL): Rechazos en el DW en la última ejecución                   | 0              | 0              | OK     |     |     |     |     |     |
| Ejecución 1 (INCREMENTAL): Control: extraídos = válidos + rechazados + duplicados     | 0              | 0              | OK     |     |     |     |     |     |
| Ejecución 1 (INCREMENTAL): Control: válidos = insertados + actualizados + sin cambios | 0              | 0              | OK     |     |     |     |     |     |

La verificación (sql/dw/10_verificar_carga.sql) compara el DW con las fuentes de forma independiente del ETL, incluidos los ingresos netos y el margen recalculados desde las fuentes.

## Construcción reproducible del paquete y del proyecto

- scripts/ssis/generar_paquete_ssis.ps1 construye el paquete con el modelo de objetos oficial de SSIS 17 (Windows PowerShell 5.1 y C# compilado en memoria). Las columnas del flujo de datos se leen de las bases reales y el paquete se valida con el motor de SSIS antes de guardarlo.
- scripts/ssis/generar_proyecto_ssis.ps1 genera la solución y el proyecto de Visual Studio (SSIS Projects 17, SQLServer2025) con el manifiesto sincronizado con el paquete.
- El proyecto se abrió y ejecutó en Visual Studio 2026 sin cambios funcionales (capturas anteriores).

Comandos:

- pwsh scripts/08_integracion_dw.ps1 (instala la integración del DW)
- pwsh scripts/09_ssis.ps1 -Ejecuciones 2 (ejecuta el paquete con dtexec y verifica)
- pwsh scripts/09_ssis.ps1 -Generar (recrea el paquete y el proyecto)
- Visual Studio: abrir ssis/SC360_SSIS.sln y ejecutar con F5

## Evidencias

- evidencias/fase5/ejecucion_ssis.txt, dtexec_validacion.txt y dtexec_ejecucion_*.txt
- evidencias/fase5/prueba_integracion_sql.txt (simulación previa desde SQL)
- evidencias/fase5/paquete_ssis.png y flujo_datos_ssis.png

## Criterios de cierre

- [x] Conexión con SQL Server operacional y extracción de ventas y detalles (flujo de datos de SSIS)
- [x] Consumo de las tablas intermedias generadas por KNIME
- [x] Estructuras y tipos homologados; información de Odoo, SQL Server y CSV integrada
- [x] Relaciones entre clientes, productos, sucursales, ventas y detalles validadas, con rechazos registrados
- [x] Dimensiones y tablas de hechos del DW cargadas
- [x] Cantidades extraídas, duplicadas, corregidas, rechazadas, válidas y cargadas registradas por fuente
- [x] Carga inicial e incremental por comparación de claves; la reejecución no genera duplicados
