# SmartCommerce 360

**Informe técnico del proyecto de integración de sistemas**

[completar: universidad]

[completar: facultad]

[completar: carrera]

Asignatura: Integración de Sistemas

Evaluación: Examen supletorio, Etapa 1

Docente: [completar: docente]

Estudiante: [completar: nombre completo]

Periodo: [completar: periodo académico]

Repositorio: https://github.com/edCodee/smartcommerce-360

[completar: ciudad], diciembre de 2026

## Índice

- 1. Resumen
- 2. Introducción y objetivos
- 3. Arquitectura de la solución
- 4. Fuentes de datos y servicios
- 5. Staging y ETL con KNIME
- 6. Integración con SSIS y carga incremental
- 7. Data Warehouse
- 8. Procedimientos almacenados
- 9. Dashboard en Power BI
- 10. Segmentación de clientes con K-Means
- 11. API REST
- 12. Aplicación Flutter
- 13. Seguridad y configuración
- 14. Verificación y pruebas
- 15. Decisiones técnicas
- 16. Problemas encontrados y soluciones
- 17. Limitaciones y trabajo futuro
- 18. Conclusiones
- Anexo A. Correspondencia con la rúbrica
- Anexo B. Estructura del repositorio y documentación

## 1. Resumen

SmartCommerce 360 integra tres fuentes de datos heterogéneas de una empresa comercial con cuatro sucursales: el ERP Odoo 16, una base operacional independiente en SQL Server y archivos CSV de ventas históricas y de tendencias. La extracción y la limpieza se realizan con KNIME hacia un área de staging; la integración, la validación de relaciones y la carga incremental, con un paquete SSIS que alimenta un Data Warehouse dimensional en SQL Server.

Sobre el Data Warehouse se construyeron procedimientos almacenados parametrizados, un dashboard en Power BI, una segmentación de clientes con K-Means en Python, una API REST en FastAPI y una aplicación Flutter que consume esa API.

El almacén integra 19.650 líneas de venta (9.650 ventas) de las tres fuentes, con ingresos netos de 39.246.958,88 y un margen comercial de 11.672.936,93. Durante el proceso se descartaron y documentaron 254 registros inválidos y 102 duplicados. La solución completa se comprobó con una verificación integral automatizada de extremo a extremo, es reproducible desde cero mediante scripts y está publicada en un repositorio público sin credenciales.

## 2. Introducción y objetivos

Las empresas comerciales suelen registrar su operación en sistemas distintos que no se comunican entre sí: un ERP para la gestión diaria, bases de datos heredadas y archivos exportados con errores de captura. Esta dispersión impide responder preguntas básicas del negocio, como cuánto se vende por sucursal o qué clientes generan más valor, sin un trabajo manual propenso a errores.

### Objetivo general

Integrar las fuentes de datos de SmartCommerce 360 en un Data Warehouse confiable y explotarlo mediante reportes, analítica, servicios y una aplicación móvil, con un proceso reproducible y verificable.

### Objetivos específicos

1. Configurar Odoo 16 con el módulo SmartCommerce 360 y consumir sus servicios REST.
2. Preparar una fuente operacional en SQL Server y perfilar los CSV con inconsistencias intencionales.
3. Extraer, limpiar y validar los datos con KNIME en un área de staging, registrando rechazos y duplicados.
4. Diseñar un Data Warehouse dimensional y cargarlo con SSIS de forma inicial e incremental.
5. Implementar procedimientos almacenados parametrizados y un dashboard en Power BI.
6. Segmentar a los clientes con K-Means e interpretar los grupos obtenidos.
7. Exponer la información mediante una API REST y consumirla desde una aplicación Flutter.

## 3. Arquitectura de la solución

```
Odoo 16 (API REST) ----------+
CSV histórico y tendencias --+-- KNIME --> SC360_Staging (stg) --+
SQL Server operacional ------------------------------------------+-- SSIS --> SC360_DW
                                                                               |
          +--------------------------------------------------------------------+
          |-- rpt: procedimientos almacenados
          |-- bi:  vistas --> Power BI
          |-- ml:  segmentación K-Means (Python)
          +-- bi, rpt y ml --> API REST (FastAPI) --> aplicación Flutter
```

| Capa           | Componente                                                     | Tecnología                                               |
| -------------- | -------------------------------------------------------------- | -------------------------------------------------------- |
| Fuentes        | ERP con el módulo SmartCommerce 360                            | Odoo 16 en Docker, PostgreSQL 15 solo como motor interno |
| Fuentes        | Base operacional independiente (SC360_Operacional)             | SQL Server 2025 Developer                                |
| Fuentes        | Ventas históricas y tendencias                                 | Archivos CSV                                             |
| Staging        | Extracción, limpieza y validación (SC360_Staging, esquema stg) | KNIME Analytics Platform 5.12                            |
| Integración    | Integración de fuentes y carga inicial e incremental           | SSIS (Visual Studio 2026, DTExec de SQL Server 2025)     |
| Almacén        | Data Warehouse SC360_DW (esquemas dw, ctl, etl, rpt, bi y ml)  | SQL Server 2025                                          |
| Análisis       | Dashboard comercial                                            | Power BI Desktop 2.160                                   |
| Análisis       | Segmentación de clientes                                       | Python 3.13, pandas y scikit-learn                       |
| Servicios      | API REST de solo lectura                                       | FastAPI, uvicorn y pyodbc                                |
| Presentación   | Aplicación multiplataforma                                     | Flutter 3.47                                             |
| Automatización | Scripts reproducibles y control de versiones                   | PowerShell 7.6, Git y GitHub                             |

El staging se ubica en una base separada del Data Warehouse: KNIME solo escribe en ella, con un login de permisos mínimos, y el almacén puede reconstruirse o recargarse sin repetir la extracción. KNIME se usa donde aporta más (extracción de servicios REST y archivos, reglas de limpieza visibles) y SSIS donde es más sólido (movimiento entre bases, orquestación, control de errores y carga incremental).

## 4. Fuentes de datos y servicios

| Fuente                 | Contenido                                                                  | Volumen                                       | Acceso                                                                         |
| ---------------------- | -------------------------------------------------------------------------- | --------------------------------------------- | ------------------------------------------------------------------------------ |
| Odoo 16                | Clientes, categorías, productos, sucursales, inventario, ventas y detalles | 500, 10, 100, 4, 400, 3.000 y 9.000 registros | API REST del módulo con sesión, paginación de hasta 2.000 registros por página |
| SQL Server operacional | Ventas y detalles                                                          | 2.000 ventas y 6.000 detalles                 | Script generado por el módulo, ejecutado sin modificar                         |
| CSV histórico          | Líneas de venta con inconsistencias intencionales                          | 5.000 líneas                                  | Lectura de archivo                                                             |
| CSV de tendencias      | Factor de tendencia por producto y fecha                                   | 50 registros                                  | Lectura de archivo                                                             |

Los datos se generaron en Odoo con la semilla 3602026 (13.014 registros). Los archivos de fuentes se verificaron byte a byte contra una regeneración local del módulo y se protegen con sumas SHA256, de modo que cualquier alteración se detecta.

La verificación de la API de Odoo comprobó la autenticación, la paginación, los totales, la unicidad de claves, la integridad referencial (0 huérfanos en 7 relaciones) y las respuestas de error: 404 para recursos inexistentes, 400 para parámetros inválidos (limit mayor al permitido, offset negativo, valores no numéricos) y la redirección al inicio de sesión cuando no hay sesión.

Las tres fuentes no comparten identificadores de venta (prefijos OV y OD en Odoo, SV y SD en SQL Server, HV y HD en el CSV), pero sí los maestros: los precios y costos de los productos coinciden con el catálogo de Odoo en las tres. Por eso Odoo se adoptó como fuente maestra de las dimensiones.

![Figura 1](../evidencias/fase1/autogenerar_datos.png)

*Figura 1. Generación de los datos en Odoo con la semilla 3602026*

## 5. Staging y ETL con KNIME

La base SC360_Staging contiene una tabla por entidad de Odoo, las tablas de los CSV con sus restricciones (cantidad positiva, descuento entre 0 y 1, indicador de registro corregido) y tres tablas de control: rechazos, duplicados y control_calidad. KNIME se conecta con el login sc360_etl, que solo puede leer y escribir en el staging.

El flujo SC360_ETL se organiza en seis bloques:

| Bloque           | Función                                                                                                                                              |
| ---------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------- |
| A. Configuración | Lee la ruta del proyecto (SC360_RAIZ) y el archivo .env; el flujo no guarda contraseñas                                                              |
| B. Conexión      | Conexión a SQL Server con credenciales en variables y limpieza del staging para que la reejecución sea idéntica                                      |
| C. Odoo          | Autenticación, cookie de sesión y un componente reutilizable que pagina cada entidad (conteo, número de páginas, desplazamiento)                     |
| D. Histórico     | Corrección de formatos, eliminación de duplicados, validación de fechas, contraste con los maestros y separación de válidos y rechazos con su motivo |
| E. Tendencias    | Validación del factor de tendencia y tratamiento de la justificación vacía                                                                           |
| F. Control       | Registro de extraídos, duplicados, corregidos, rechazados, válidos y cargados por fuente                                                             |

Reglas de calidad aplicadas:

- Duplicados: se conserva la primera ocurrencia y las demás se registran en la tabla de duplicados.
- Se corrigen solo los problemas deterministas de formato y se marcan con registro_corregido.
- Se rechazan los registros que exigirían inventar información: fecha inválida, cantidad no positiva, producto inexistente (P999) y descuento fuera de 0 a 1.
- En tendencias se rechaza el factor fuera de -1 a 1 y la justificación vacía se imputa como SIN JUSTIFICACION, porque es un texto descriptivo que no afecta a las medidas.

| Fuente             | Extraídos | Duplicados | Corregidos | Rechazados                                             | Válidos y cargados |
| ------------------ | --------- | ---------- | ---------- | ------------------------------------------------------ | ------------------ |
| CSV histórico      | 5.000     | 100        | 400        | 250 (fecha 75, cantidad 75, producto 50, descuento 50) | 4.650              |
| CSV de tendencias  | 50        | 2          | 4          | 4                                                      | 44                 |
| Odoo (7 entidades) | 13.014    | 0          | 0          | 0                                                      | 13.014             |

El flujo se ejecutó dos veces y las métricas de las nueve fuentes fueron idénticas. La verificación automática (33 pruebas) compara la carga con Odoo y con los CSV y exporta los archivos procesados y rechazados. Como KNIME retiró el ejecutor por lotes desde la versión 5.9, el flujo se ejecuta desde la interfaz y se verifica después con un script.

![Figura 2](../evidencias/fase3/workflow_knime.png)

*Figura 2. Flujo SC360_ETL en KNIME*

## 6. Integración con SSIS y carga incremental

El paquete SC360_Carga_DW ejecuta seis tareas en secuencia: iniciar la ejecución, extraer las ventas de SQL Server (flujo de datos con carga rápida hacia una tabla de aterrizaje en el DW), cargar las dimensiones, cargar Fact_Ventas, cargar tendencias e inventario y finalizar la ejecución. Si una tarea falla, un manejador de errores registra la ejecución como fallida.

La lógica de integración se implementó en procedimientos del esquema etl que SSIS orquesta:

- Dimensiones: MERGE con un hash de atributos, de modo que solo se actualizan los registros que cambiaron (cambio lento de tipo 1).
- Ventas: homologación de textos y escalas (por ejemplo, el descuento de SQL Server pasa de decimal(5,2) a decimal(5,4)), integración de las tres fuentes, validación de las relaciones con las dimensiones y registro de rechazos en ctl.Rechazos_DW.
- Carga incremental: la clave natural sistema_origen más id_detalle_origen identifica cada línea; las nuevas se insertan, las modificadas se actualizan y las demás se cuentan como sin cambios.
- Control: cada ejecución queda registrada como INICIAL o INCREMENTAL, con sus conteos por tabla.

El paquete se genera por código con el modelo de objetos de SSIS, se abre en Visual Studio 2026 y no guarda datos sensibles (DontSaveSensitive, autenticación de Windows). En siete ejecuciones, la primera cargó 19.650 líneas en 1,4 segundos y las seis siguientes insertaron 0 líneas y encontraron 19.650 sin cambios, lo que demuestra que la carga incremental es idempotente.

![Figura 3](../evidencias/fase5/paquete_ssis.png)

*Figura 3. Flujo de control del paquete SSIS*

![Figura 4](../evidencias/fase5/flujo_datos_ssis.png)

*Figura 4. Flujo de datos del paquete SSIS*

## 7. Data Warehouse

El almacén SC360_DW sigue un modelo en estrella:

| Tabla           | Tipo      | Granularidad y claves                                                                              |
| --------------- | --------- | -------------------------------------------------------------------------------------------------- |
| Dim_Cliente     | Dimensión | Un cliente; clave sustituta y clave de negocio única; rango de edad y hash de atributos calculados |
| Dim_Producto    | Dimensión | Un producto con su categoría incluida (sin copo de nieve)                                          |
| Dim_Sucursal    | Dimensión | Una sucursal                                                                                       |
| Dim_Fecha       | Dimensión | Un día de 2025 a 2027 (1.095 fechas), clave AAAAMMDD y nombres en español                          |
| Fact_Ventas     | Hecho     | Una línea de venta; clave única por sistema de origen y detalle                                    |
| Fact_Tendencias | Hecho     | Un factor de tendencia por producto y fecha                                                        |
| Fact_Inventario | Hecho     | Stock por producto y sucursal                                                                      |

Las medidas de Fact_Ventas se calculan y persisten en la tabla, por lo que todas las capas usan la misma definición:

- Total bruto = cantidad × precio
- Total neto = total bruto × (1 − descuento)
- Costo total = cantidad × costo
- Margen = total neto − costo total

Las dimensiones incluyen un miembro desconocido (clave -1). Las restricciones del modelo impiden duplicados, descuentos fuera de 0 a 1, cantidades no positivas, sistemas de origen no válidos y referencias a clientes o fechas inexistentes; 27 pruebas de integridad, ejecutadas dentro de transacciones que se revierten, lo confirman. El resultado de la carga es de 19.650 líneas, 9.650 ventas, 500 clientes, 100 productos, 4 sucursales, 44 tendencias y 400 registros de inventario.

## 8. Procedimientos almacenados

| Procedimiento                   | Parámetros                                                                                         | Resultado                                                      |
| ------------------------------- | -------------------------------------------------------------------------------------------------- | -------------------------------------------------------------- |
| rpt.usp_ventas_por_rango        | Rango de fechas, agrupación (DIA, MES o TOTAL), sucursal y sistema de origen opcionales            | Ventas, unidades, ingresos, descuentos y margen del periodo    |
| rpt.usp_ranking_productos       | Rango de fechas, criterio (INGRESOS o UNIDADES), top de 1 a 1.000, categoría y sucursal opcionales | Posición, producto, unidades, ingresos, margen y participación |
| rpt.usp_comportamiento_clientes | Rango de fechas, orden (GASTO, FRECUENCIA o RECENCIA), top y ciudad opcional                       | Gasto, frecuencia, recencia y ticket por cliente               |

Los procedimientos validan sus parámetros y devuelven errores numerados (50101 a 50124) con mensajes en español, no usan SQL dinámico y cuentan la frecuencia como ventas distintas por sistema e identificador. Las 39 pruebas comprueban los totales del DW (ingresos netos 39.246.958,88; margen 11.672.936,93; 9.650 ventas; 58.679 unidades; descuentos 3.174.513,03), la suma del 100 % en las participaciones y cada caso de error. El producto con más ingresos es P100 con 860.612,86.

## 9. Dashboard en Power BI

El dashboard se conecta a vistas del esquema bi, que funcionan como capa semántica: nombres legibles, un identificador de venta único entre sistemas y un contrato estable aunque cambie el modelo físico. El modelo tiene 8 tablas, 8 relaciones de muchos a uno, los parámetros Servidor y BaseDatos y 16 medidas DAX, entre ellas ingresos netos, unidades, clientes con compras, margen comercial y porcentual, ticket promedio, variación mensual y stock total.

La página Resumen comercial incluye tarjetas de indicadores, segmentadores de fecha, sucursal y categoría, la evolución mensual, la distribución por categoría, el top 10 de productos, las ventas por sucursal y una tabla de clientes. El proyecto se guarda en formato PBIP (texto, versionable) y también como .pbix.

Los valores se contrastaron con el DW, sin filtros y con cuatro combinaciones de filtros (por ejemplo, la sucursal Quito suma 10.056.882,31 en 2.438 ventas). La actualización se demostró de extremo a extremo:

| Indicador          | Antes         | Con la venta de prueba |
| ------------------ | ------------- | ---------------------- |
| Ingresos netos     | 39.246.958,88 | 39.253.379,93          |
| Unidades vendidas  | 58.679        | 58.689                 |
| Margen comercial   | 11.672.936,93 | 11.674.720,58          |
| Cantidad de ventas | 9.650         | 9.651                  |

La venta de prueba se insertó en la fuente operacional, se cargó con SSIS, se reflejó al actualizar Power BI y luego se revirtió.

![Figura 5](../evidencias/fase7/dashboard.png)

*Figura 5. Dashboard Resumen comercial en Power BI*

## 10. Segmentación de clientes con K-Means

Se construyó un registro por cliente con compras (500) a partir del DW, con tres variables: edad, gasto total y frecuencia de compra (ventas distintas). Las variables se estandarizaron con StandardScaler para que ninguna domine por su escala. Se evaluaron valores de k de 2 a 8 con la inercia y el coeficiente Silhouette, y se eligió k = 3 por su equilibrio entre separación e interpretabilidad comercial (Silhouette 0,309444, que indica una estructura moderada). El modelo usa n_init = 10 y la semilla 3602026.

| Clúster | Segmento            | Clientes | Gasto promedio | Frecuencia | Edad promedio | Participación en ingresos |
| ------- | ------------------- | -------- | -------------- | ---------- | ------------- | ------------------------- |
| 3       | Alto valor          | 207      | 97.162,26      | 22,66      | 50,3          | 51,25 %                   |
| 2       | Bajo valor, mayores | 161      | 67.086,28      | 17,16      | 66,2          | 27,52 %                   |
| 1       | Bajo valor, jóvenes | 132      | 63.132,26      | 16,65      | 33,2          | 21,23 %                   |

El segmento de alto valor reúne al 41 % de los clientes y genera más de la mitad de los ingresos, por lo que conviene priorizar su retención. Los dos segmentos de bajo valor se distinguen por la edad, lo que permite diseñar acciones de activación diferenciadas. Deportes es la categoría principal en los tres grupos, de modo que la categoría no distingue a los segmentos.

Los resultados se guardan en el esquema ml (modelo, resumen por clúster y asignación por cliente) con un único modelo vigente que consumen la API y la aplicación. Al reentrenar con la misma semilla, ningún cliente cambió de clúster y el Silhouette fue idéntico (11 pruebas).

![Figura 6](../evidencias/fase8/kmeans_edad_gasto.png)

*Figura 6. K-Means: kmeans edad gasto*

![Figura 7](../evidencias/fase8/kmeans_evaluacion_k.png)

*Figura 7. K-Means: kmeans evaluacion k*

![Figura 8](../evidencias/fase8/kmeans_frecuencia_gasto.png)

*Figura 8. K-Means: kmeans frecuencia gasto*

![Figura 9](../evidencias/fase8/kmeans_perfiles.png)

*Figura 9. K-Means: kmeans perfiles*

## 11. API REST

La API, construida con FastAPI, expone once servicios GET bajo /api/v1 y publica su documentación interactiva en /docs y su contrato en OpenAPI.

| Servicio                | URL                        | Parámetros principales                                  |
| ----------------------- | -------------------------- | ------------------------------------------------------- |
| Salud                   | /salud                     | -                                                       |
| Catálogos               | /catalogos                 | -                                                       |
| Indicadores comerciales | /indicadores               | fecha_inicio, fecha_fin, id_sucursal, id_categoria      |
| Indicadores mensuales   | /indicadores/mensual       | los mismos filtros                                      |
| Ranking de productos    | /productos/ranking         | criterio, top y filtros (usa rpt.usp_ranking_productos) |
| Producto                | /productos/{id_producto}   | identificador y filtros                                 |
| Sucursales              | /sucursales                | fecha_inicio, fecha_fin, id_categoria                   |
| Clústeres               | /clusters                  | -                                                       |
| Clúster                 | /clusters/{cluster}        | número de clúster                                       |
| Segmentación            | /segmentacion              | cluster, ciudad, buscar, pagina, tamano                 |
| Cliente segmentado      | /segmentacion/{id_cliente} | identificador                                           |

Todas las consultas son parametrizadas. Los errores tienen un formato único con estado, código, mensaje y detalle: 400 para parámetros inválidos o rangos de fechas invertidos, 404 para recursos inexistentes, 503 cuando la base de datos no está disponible y 500 para errores inesperados, sin exponer detalles internos. La API usa el login sc360_api, que solo puede leer las vistas bi y ml y ejecutar los procedimientos rpt. Las 34 pruebas comparan cada respuesta con el DW, verifican nueve casos de error, confirman que el login no puede leer las tablas dw y que el código no contiene credenciales.

## 12. Aplicación Flutter

La aplicación consume la API y no contiene valores de negocio: todos los datos se obtienen en tiempo de ejecución.

| Vista       | Contenido                                                                                                    |
| ----------- | ------------------------------------------------------------------------------------------------------------ |
| Indicadores | Siete tarjetas, filtros de sucursal, categoría y rango de fechas y la evolución mensual de ingresos y margen |
| Productos   | Ranking por ingresos o unidades con top configurable                                                         |
| Sucursales  | Indicadores y participación de cada sucursal                                                                 |
| Clústeres   | Modelo vigente y perfil, interpretación y uso comercial de cada segmento                                     |
| Clientes    | Búsqueda, filtro por clúster, paginación y detalle del cliente                                               |

Cada vista maneja los estados de carga, sin información y error. El error distingue la falta de conexión de los errores devueltos por la API y ofrece reintentar. La URL de la API se adapta a la plataforma (127.0.0.1 en web y escritorio, 10.0.2.2 en el emulador de Android) y puede cambiarse sin modificar el código. La aplicación pasa el análisis estático sin observaciones, 11 pruebas construidas con respuestas reales de la API y la compilación web.

## 13. Seguridad y configuración

| Medida                        | Aplicación                                                                                                                                            |
| ----------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| Secretos fuera del código     | Las contraseñas se generan en .env, que git ignora; el repositorio solo publica .env.example                                                          |
| Mínimo privilegio             | sc360_etl solo lee y escribe en el staging; sc360_api solo lee bi y ml y ejecuta rpt                                                                  |
| Herramientas sin credenciales | El flujo KNIME lee la configuración al ejecutarse; el paquete SSIS usa DontSaveSensitive y autenticación de Windows                                   |
| Detección de secretos         | Gitleaks en cada publicación y sobre todo el historial; búsqueda de las contraseñas en los commits y dentro de los archivos comprimidos .knwf y .pbix |
| Exposición controlada         | Odoo publicado solo en 127.0.0.1 y PostgreSQL sin puertos publicados                                                                                  |

## 14. Verificación y pruebas

| Componente         | Verificación                                        | Resultado     |
| ------------------ | --------------------------------------------------- | ------------- |
| API de Odoo        | Paginación, totales, claves, integridad y errores   | OK            |
| ETL con KNIME      | Contraste con Odoo y los CSV y reejecución idéntica | 33 pruebas OK |
| Data Warehouse     | Estructura, fórmulas e integridad                   | 27 pruebas OK |
| Integración del DW | Simulación de la carga inicial e incremental        | 42 pruebas OK |
| Procedimientos     | Totales, participaciones y errores                  | 39 pruebas OK |
| Power BI           | Demostración de actualización                       | 23 pruebas OK |
| K-Means            | Consistencia con el DW y reproducibilidad           | 11 pruebas OK |
| API REST           | Servicios, errores y seguridad                      | 34 pruebas OK |
| Flutter            | Análisis, pruebas y compilación                     | 11 pruebas OK |

La verificación integral recorre la solución completa en un solo paso: la API de Odoo, 24 controles de la cadena de datos (operacional, staging, DW y K-Means), KNIME, una ejecución real del paquete SSIS, los procedimientos, una actualización de extremo a extremo (venta agregada, cargada y revertida), la API y Flutter. Terminó con 9 etapas y 26 controles en OK. Una auditoría final confirma que están todos los entregables, que los CSV tienen las filas esperadas, que las fuentes están intactas y que no hay secretos ni artefactos generados en el repositorio.

## 15. Decisiones técnicas

| Decisión                                                   | Alternativa considerada                               | Justificación                                                                                               |
| ---------------------------------------------------------- | ----------------------------------------------------- | ----------------------------------------------------------------------------------------------------------- |
| Odoo 16 en Docker con PostgreSQL interno                   | Instalación local o máquina virtual                   | Entorno aislado y reproducible con un archivo; PostgreSQL queda como motor interno, como exige el enunciado |
| Conexión a Odoo por 127.0.0.1                              | localhost                                             | En Windows, localhost resuelve primero a IPv6 y cada petición tardaba unos 21 segundos                      |
| Staging en una base separada                               | Tablas de staging dentro del DW                       | Separa responsabilidades, permite permisos mínimos para KNIME y recargar el DW sin repetir la extracción    |
| KNIME para extraer y limpiar, SSIS para integrar y cargar  | Una sola herramienta                                  | Cada herramienta se usa en su fortaleza, como pide el enunciado                                             |
| Odoo como fuente maestra de las dimensiones                | Combinar maestros de varias fuentes                   | Los catálogos coinciden en las tres fuentes y Odoo es el sistema de registro                                |
| Corregir solo lo determinista y rechazar el resto          | Imputar valores faltantes o inválidos                 | Evita inventar datos de negocio; cada rechazo queda trazable con su motivo                                  |
| Imputar SIN JUSTIFICACION en tendencias                    | Rechazar el registro                                  | Es un texto descriptivo que no afecta a las medidas                                                         |
| Conservar la primera ocurrencia de los duplicados          | Conservar la última                                   | Criterio estable y reproducible; los descartes quedan registrados                                           |
| Granularidad de línea de venta en Fact_Ventas              | Granularidad de venta                                 | Permite analizar por producto sin perder el total por venta                                                 |
| Hechos separados para tendencias e inventario              | Integrarlos en Fact_Ventas                            | Tienen granularidades distintas                                                                             |
| Clave natural de sistema de origen más detalle             | Clave sustituta sola                                  | Los identificadores no colisionan entre sistemas y la carga incremental es idempotente                      |
| Medidas calculadas y persistidas                           | Calcularlas en cada reporte                           | Una sola definición para SQL, Power BI, la API y la aplicación                                              |
| Miembro desconocido -1 en las dimensiones                  | Permitir claves nulas                                 | Mantiene la integridad referencial en todo el modelo                                                        |
| Lógica de carga en procedimientos orquestados por SSIS     | Toda la lógica dentro del paquete                     | Operaciones por conjuntos, comprobables desde SQL y versionables como texto                                 |
| Paquete SSIS generado por código                           | Diseño manual en Visual Studio                        | Reproducible y revisable; el resultado se abre y ejecuta en Visual Studio                                   |
| Vistas bi como capa semántica                              | Conectar Power BI a las tablas                        | Nombres legibles y un contrato estable para el reporte                                                      |
| Proyecto PBIP además del .pbix                             | Solo .pbix                                            | El formato de texto se puede versionar y revisar                                                            |
| Procedimientos sin SQL dinámico                            | SQL dinámico para los filtros                         | Evita inyección SQL; los parámetros se validan con errores claros                                           |
| K-Means con variables estandarizadas, k = 3 y semilla fija | Variables sin escalar o k elegido solo por la inercia | Ninguna variable domina por su escala, los grupos son interpretables y el resultado es reproducible         |
| FastAPI                                                    | Flask o ASP.NET                                       | Validación de parámetros y documentación OpenAPI automáticas, con Python ya presente en el proyecto         |
| Login de solo lectura para la API                          | Usar la cuenta de Windows o un administrador          | Limita el impacto de una falla de seguridad en la API                                                       |
| Gráficos de Flutter dibujados con widgets                  | Librerías externas de gráficos                        | Una sola dependencia (http) y sin roturas por cambios de versión                                            |
| Automatización con scripts de PowerShell                   | Pasos manuales documentados                           | Cada fase se repite y se verifica igual en cualquier equipo                                                 |

## 16. Problemas encontrados y soluciones

| Problema                                                                   | Causa                                                  | Solución                                                           |
| -------------------------------------------------------------------------- | ------------------------------------------------------ | ------------------------------------------------------------------ |
| Peticiones a Odoo de unos 21 segundos                                      | Resolución de localhost a IPv6                         | Uso de 127.0.0.1                                                   |
| No se puede ejecutar KNIME por lotes                                       | El ejecutor por lotes se retiró desde KNIME 5.9        | Ejecución desde la interfaz y verificación posterior con un script |
| El control de calidad se registraba antes de terminar la carga de detalles | Faltaba una conexión en el flujo KNIME                 | Se conectó la carga de detalles al registro de control             |
| PowerShell no podía construir el flujo de datos de SSIS                    | Conversión del objeto COM no disponible                | Código C# compilado en memoria dentro de Windows PowerShell 5.1    |
| Power BI Desktop no se puede automatizar directamente                      | No ofrece una interfaz de comandos para crear reportes | Proyecto PBIP generado en texto y guardado como .pbix              |
| Tablas Markdown desordenadas en la documentación                           | Un error de precedencia en el generador de tablas      | Reparación automática de todas las tablas y realineación           |
| Emulador de Android desconectado                                           | Instantánea de arranque dañada                         | Reinicio de adb y arranque sin instantánea                         |
| Navegador Chrome no disponible                                             | No instalado en el equipo                              | Ejecución de la aplicación en Edge                                 |

## 17. Limitaciones y trabajo futuro

- El flujo KNIME se ejecuta manualmente; con KNIME Business Hub podría programarse.
- La actualización de Power BI es manual; publicarlo en el servicio de Power BI con una puerta de enlace permitiría programarla.
- La API no autentica usuarios porque es de solo lectura y local; en producción necesitaría HTTPS y autenticación con tokens.
- Las dimensiones aplican cambio lento de tipo 1 y no guardan historial; el tipo 2 permitiría análisis históricos de atributos.
- El Silhouette de 0,309 indica una separación moderada; podrían probarse otras variables (recencia, categoría) u otros algoritmos.
- Los datos son sintéticos y la automatización está orientada a Windows.

## 18. Conclusiones

Se integraron tres fuentes heterogéneas en un Data Warehouse dimensional confiable: cada registro es trazable hasta su fuente, cada descarte tiene un motivo registrado y la carga incremental es idempotente. La división entre KNIME y SSIS, con un staging intermedio, permitió separar la limpieza de la integración y aplicar permisos mínimos en cada etapa.

Sobre el almacén se construyeron todas las capas de explotación pedidas (procedimientos, dashboard, segmentación, API y aplicación), y todas usan las mismas definiciones de las medidas, por lo que los valores coinciden en todas ellas. La segmentación identificó un grupo de alto valor que concentra más de la mitad de los ingresos, una información accionable para el negocio.

Finalmente, la automatización con scripts y la verificación integral convierten el proyecto en una solución reproducible: cualquier persona puede reconstruirlo desde cero y comprobar que obtiene los mismos resultados.

## Anexo A. Correspondencia con la rúbrica

| Criterio                              | Puntaje | Evidencia en el repositorio                                                                                     |
| ------------------------------------- | ------- | --------------------------------------------------------------------------------------------------------------- |
| Configuración y consumo de servicios  | 0,50    | odoo/docker-compose.yml, scripts/01_odoo_levantar.ps1, scripts/02_verificar_api_odoo.ps1, docs/01_fase1_odoo.md |
| Procesos ETL                          | 0,75    | knime/SC360_ETL.knwf, ssis/, sql/staging/, sql/dw/09_etl_integracion.sql, datos/, docs/03 y docs/05             |
| Data Warehouse                        | 0,75    | sql/dw/, docs/04_fase4_data_warehouse.md                                                                        |
| Power BI y procedimientos almacenados | 0,50    | powerbi/, sql/procedimientos/, sql/dw/11_vistas_bi.sql, docs/06 y docs/07                                       |
| K-Means                               | 0,75    | ml/, sql/ml/, docs/08_fase8_kmeans.md                                                                           |
| API REST y Flutter                    | 0,75    | api/, app/, docs/api/openapi.json, docs/09 y docs/10                                                            |
| Total                                 | 4,00    |                                                                                                                 |

## Anexo B. Estructura del repositorio y documentación

| Carpeta     | Contenido                                                                                                           |
| ----------- | ------------------------------------------------------------------------------------------------------------------- |
| fuentes/    | Módulo de Odoo original y archivos generados, con sumas SHA256                                                      |
| odoo/       | Docker Compose de Odoo 16 y PostgreSQL 15                                                                           |
| sql/        | Scripts de las bases operacional, staging y DW, procedimientos, consultas de SSIS, esquema ml y seguridad de la API |
| knime/      | Flujo SC360_ETL                                                                                                     |
| ssis/       | Solución y proyecto SSIS con el paquete SC360_Carga_DW                                                              |
| datos/      | CSV procesados, rechazados y duplicados                                                                             |
| powerbi/    | Dashboard en .pbix y proyecto PBIP                                                                                  |
| ml/         | Segmentación K-Means y resultados                                                                                   |
| api/        | API REST                                                                                                            |
| app/        | Aplicación Flutter                                                                                                  |
| scripts/    | Automatización de todas las fases, auditoría y verificación integral                                                |
| docs/       | Un documento por fase, la guía de replicación, el contrato OpenAPI y este informe                                   |
| evidencias/ | Salidas de las verificaciones y capturas de cada fase                                                               |

La guía para replicar el proyecto desde cero está en docs/11_guia_replicacion.md.

