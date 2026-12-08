# Fase 3 - Staging Area en SQL Server y ETL con KNIME

Fecha de verificación: 2026-12-08 02:11

## Objetivo

Extraer con KNIME la información completa de Odoo (servicios REST con paginación) y de los CSV históricos, identificar duplicados, tratar valores faltantes, normalizar textos y fechas, verificar y convertir tipos, validar cantidades, precios, descuentos y factores, comprobar la existencia de clientes, productos y sucursales, y separar los registros válidos de los que no pueden corregirse, conservando el motivo.

## Decisión: tablas intermedias en SQL Server (Staging Area)

| Criterio | Staging en SQL Server (elegido) | CSV limpios |
|---|---|---|
| Tipos de datos | Garantizados por el esquema (date, int, decimal) | Texto; SSIS debe volver a tipar |
| Integridad | Claves primarias y CHECK impiden cargar duplicados o valores fuera de rango | Sin restricciones |
| Trazabilidad | Rechazos y duplicados consultables con su motivo; control por ejecución | Archivos sueltos |
| Reejecución | Limpieza y recarga mediante procedimientos | Sobrescritura de archivos |
| Consumo por SSIS | Misma tecnología y conexión que la fuente operacional | Conexiones de archivo adicionales |

Los CSV procesados y rechazados se entregan igualmente: se exportan desde staging a datos/procesados y datos/rechazados con scripts/06_verificar_etl_knime.ps1.

## Estructura de la Staging Area (SC360_Staging, esquema stg)

| Tabla | Contenido |
|---|---|
| odoo_clientes, odoo_categorias, odoo_productos, odoo_sucursales, odoo_inventario, odoo_ventas, odoo_detalles | Entidades extraídas de la API de Odoo |
| csv_ventas_historicas, csv_tendencias | Registros válidos de los CSV, incluidos los corregidos (registro_corregido = 1) |
| rechazos | Registros que no pueden corregirse, con fuente, clave, motivo y datos originales |
| duplicados | Registros eliminados por clave de negocio repetida, con sus datos originales |
| control_calidad | Conteos por ejecución y fuente: extraídos, duplicados, corregidos, rechazados, válidos y cargados |

Procedimientos: stg.usp_limpiar_staging (vacía la instantánea anterior al inicio de cada ejecución) y stg.usp_registrar_control (registra los conteos al final). Scripts: sql/staging/01 a 04.

## Seguridad

- KNIME se conecta con el login sc360_etl (autenticación SQL), con lectura y escritura solo en SC360_Staging, sin acceso a la fuente operacional ni privilegios de servidor.
- El workflow no contiene credenciales: lee .env en cada ejecución a partir de la variable de usuario SC360_RAIZ y convierte la contraseña en credencial con Variable to Credentials.
- El .knwf se versiona reseteado, sin datos de ejecución; antes de cada commit se verifica que no contenga ninguna contraseña del .env y se ejecuta Gitleaks.

## Workflow knime/SC360_ETL.knwf

| Sección | Función |
|---|---|
| A. Configuración | Rutas del proyecto desde SC360_RAIZ; lectura de .env como variables |
| B. Conexión | Microsoft SQL Server Connector (driver JDBC oficial) y ejecución de stg.usp_limpiar_staging |
| C. Odoo | Inicio de sesión (POST /web/session/authenticate, cookie session_id) y componente Extraer entidad Odoo para las 7 entidades |
| D. Histórico | Lectura, corrección, normalización, duplicados, validación, existencia de claves y separación válidos/rechazados |
| E. Tendencias | El mismo patrón, con imputación de la justificación vacía |
| F. Control | Merge Variables espera las 13 cargas y ejecuta stg.usp_registrar_control |

Componente Extraer entidad Odoo (paginación dinámica): consulta el total con limit=1, calcula páginas = ceil(total / 2000) y recorre cada página con Counting Loop Start (offset = iteración × 2000) hasta reunir todos los registros; luego convierte el JSON en tabla. No depende de offsets fijos, por lo que se adapta si cambia el volumen de datos.

Tratamiento de calidad en los CSV, en este orden:

1. Se conserva la fila original en datos_originales para trazabilidad.
2. Se marca registro_corregido si algún identificador tiene espacios al inicio o al final (y, en tendencias, si la justificación está vacía).
3. Normalización: strip sobre todas las columnas; en tendencias, la justificación vacía se imputa como SIN JUSTIFICACION.
4. Duplicados por clave de negocio (id_detalle, id_tendencia): se conserva la primera ocurrencia y el resto va a stg.duplicados.
5. Fechas: conversión a fecha y vuelta a texto; si no coincide con el original (por ejemplo 2026-02-31), la fecha es inexistente.
6. Existencia de claves: Joiner contra los maestros extraídos de Odoo (clientes, productos, sucursales).
7. Reglas de rechazo en orden, la primera que se cumple define el motivo: campo obligatorio vacío, fecha inválida, cantidad no entera o no positiva, descuento fuera de 0 a 1, factor fuera de -1 a 1, precio o costo con formato inválido, cliente, producto o sucursal inexistente.
8. Conversión de tipos de los válidos (Integer, Double, Date) y carga en staging; los rechazados se cargan en stg.rechazos con su motivo.

## Ejecución y reejecución

El workflow se ejecuta en KNIME con Execute all. Cada ejecución vacía la instantánea anterior y registra sus conteos en stg.control_calidad con un identificador propio, por lo que reejecutar no duplica registros.

KNIME dejó de distribuir el Batch Executor a partir de la versión 5.9, de modo que la ejecución sin interfaz no está disponible en KNIME 5.12. La verificación posterior sí está automatizada: pwsh scripts/06_verificar_etl_knime.ps1 compara la última ejecución con fuentes independientes, comprueba que las dos últimas ejecuciones sean idénticas y exporta los CSV procesados y rechazados.

Reejecución verificada: KNIME-20261208-021047 y KNIME-20261208-021121: métricas idénticas en las 9 fuentes

## Resultados

Control de calidad de la última ejecución:

| Fuente | Extraidos | Duplicados | Corregidos | Rechazados | Validos | Cargados | |---|---|---|---|---|---|---|
| odoo_categorias | 10 | 0 | 0 | 0 | 10 | 10 |
| odoo_clientes | 500 | 0 | 0 | 0 | 500 | 500 |
| odoo_detalles | 9000 | 0 | 0 | 0 | 9000 | 9000 |
| odoo_inventario | 400 | 0 | 0 | 0 | 400 | 400 |
| odoo_productos | 100 | 0 | 0 | 0 | 100 | 100 |
| odoo_sucursales | 4 | 0 | 0 | 0 | 4 | 4 |
| odoo_ventas | 3000 | 0 | 0 | 0 | 3000 | 3000 |
| tendencias.csv | 50 | 2 | 4 | 4 | 44 | 44 |
| ventas_historicas.csv | 5000 | 100 | 400 | 250 | 4650 | 4650 |

Los registros corregidos que superan las validaciones se cuentan como válidos, no como un grupo adicional. Los resultados coinciden con la línea base calculada en la Fase 2.

Rechazos por motivo:

| Fuente | Motivo | Registros | |---|---|---|
| tendencias.csv | Factor de tendencia fuera del rango -1 a 1 | 2 |
| tendencias.csv | Producto inexistente en Odoo | 2 |
| ventas_historicas.csv | Cantidad no entera o no positiva | 75 |
| ventas_historicas.csv | Descuento fuera del rango 0 a 1 | 50 |
| ventas_historicas.csv | Fecha inexistente o con formato inválido | 75 |
| ventas_historicas.csv | Producto inexistente en Odoo | 50 |

Verificaciones automáticas contra fuentes independientes (totales de la API de Odoo y filas de los CSV originales) y de reejecución:

| Prueba | Esperado | Obtenido | Estado | |---|---|---|---|
| Fuentes registradas en la última ejecución | 9 | 9 | OK |
| odoo_categorias: extraídos = fuente original | 10 | 10 | OK |
| odoo_categorias: extraídos = válidos + rechazados + duplicados | 10 | 10 | OK |
| odoo_categorias: válidos = registros en staging | 10 | 10 | OK |
| odoo_clientes: extraídos = fuente original | 500 | 500 | OK |
| odoo_clientes: extraídos = válidos + rechazados + duplicados | 500 | 500 | OK |
| odoo_clientes: válidos = registros en staging | 500 | 500 | OK |
| odoo_detalles: extraídos = fuente original | 9000 | 9000 | OK |
| odoo_detalles: extraídos = válidos + rechazados + duplicados | 9000 | 9000 | OK |
| odoo_detalles: válidos = registros en staging | 9000 | 9000 | OK |
| odoo_inventario: extraídos = fuente original | 400 | 400 | OK |
| odoo_inventario: extraídos = válidos + rechazados + duplicados | 400 | 400 | OK |
| odoo_inventario: válidos = registros en staging | 400 | 400 | OK |
| odoo_productos: extraídos = fuente original | 100 | 100 | OK |
| odoo_productos: extraídos = válidos + rechazados + duplicados | 100 | 100 | OK |
| odoo_productos: válidos = registros en staging | 100 | 100 | OK |
| odoo_sucursales: extraídos = fuente original | 4 | 4 | OK |
| odoo_sucursales: extraídos = válidos + rechazados + duplicados | 4 | 4 | OK |
| odoo_sucursales: válidos = registros en staging | 4 | 4 | OK |
| odoo_ventas: extraídos = fuente original | 3000 | 3000 | OK |
| odoo_ventas: extraídos = válidos + rechazados + duplicados | 3000 | 3000 | OK |
| odoo_ventas: válidos = registros en staging | 3000 | 3000 | OK |
| tendencias.csv: extraídos = fuente original | 50 | 50 | OK |
| tendencias.csv: extraídos = válidos + rechazados + duplicados | 50 | 50 | OK |
| tendencias.csv: válidos = registros en staging | 44 | 44 | OK |
| ventas_historicas.csv: extraídos = fuente original | 5000 | 5000 | OK |
| ventas_historicas.csv: extraídos = válidos + rechazados + duplicados | 5000 | 5000 | OK |
| ventas_historicas.csv: válidos = registros en staging | 4650 | 4650 | OK |
| Rechazos en staging = suma de rechazados | 254 | 254 | OK |
| Duplicados en staging = suma de duplicados | 102 | 102 | OK |
| ventas_historicas.csv: coincide con la línea base de la Fase 2 | 5000/100/400/250/4650 | 5000/100/400/250/4650 | OK |
| tendencias.csv: coincide con la línea base de la Fase 2 | 50/2/4/4/44 | 50/2/4/4/44 | OK |
| Reejecución: las dos últimas ejecuciones tienen métricas idénticas | odoo_categorias=10/0/0/0/10/10;odoo_clientes=500/0/0/0/500/500;odoo_detalles=9000/0/0/0/9000/9000;odoo_inventario=400/0/0/0/400/400;odoo_productos=100/0/0/0/100/100;odoo_sucursales=4/0/0/0/4/4;odoo_ventas=3000/0/0/0/3000/3000;tendencias.csv=50/2/4/4/44/44;ventas_historicas.csv=5000/100/400/250/4650/4650 | odoo_categorias=10/0/0/0/10/10;odoo_clientes=500/0/0/0/500/500;odoo_detalles=9000/0/0/0/9000/9000;odoo_inventario=400/0/0/0/400/400;odoo_productos=100/0/0/0/100/100;odoo_sucursales=4/0/0/0/4/4;odoo_ventas=3000/0/0/0/3000/3000;tendencias.csv=50/2/4/4/44/44;ventas_historicas.csv=5000/100/400/250/4650/4650 | OK |

## Archivos entregables

| Archivo | Registros | |---|---|
| datos/procesados/ventas_historicas_procesado.csv | 4650 |
| datos/procesados/tendencias_procesado.csv | 44 |
| datos/rechazados/rechazos.csv | 254 |
| datos/rechazados/duplicados.csv | 102 |

- knime/SC360_ETL.knwf (workflow exportado sin datos)
- sql/staging/01_crear_staging.sql, 02_seguridad_etl.sql, 03_verificar_staging.sql y 04_procedimientos_staging.sql

## Evidencias

- evidencias/fase3/verificacion_etl_knime.txt y control_calidad.csv
- evidencias/fase3/staging.txt y knime_entorno.txt
- Captura del workflow: evidencias/fase3/workflow_knime.png

## Criterios de cierre

- [x] Servicios de Odoo consumidos con paginación dinámica (13.014 registros)
- [x] CSV extraídos sin modificar los originales
- [x] Duplicados por clave de negocio identificados y separados
- [x] Valores faltantes tratados; textos, espacios y fechas normalizados
- [x] Tipos verificados y convertidos; cantidades, precios, descuentos y factores validados
- [x] Existencia de clientes, productos y sucursales comprobada
- [x] Registros válidos y rechazados separados, con motivo de exclusión
- [x] Resultados en Staging Area, con la decisión justificada
- [x] Reejecución sin duplicados verificada
