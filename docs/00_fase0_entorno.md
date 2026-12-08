# Fase 0 - Verificación del entorno y organización

## Objetivo

Verificar las herramientas, analizar el módulo entregado y dejar una estructura de proyecto reproducible antes de implementar.

## Entorno verificado (2026-12-07)

| Componente                   | Versión                                                | Uso en la plataforma                        |
| ---------------------------- | ------------------------------------------------------ | ------------------------------------------- |
| Windows 11 Home              | 10.0.26300                                             | Equipo de desarrollo y evaluación           |
| PowerShell                   | 7.6.10                                                 | Automatización                              |
| SQL Server                   | 2025 Enterprise Developer 17.0.1155.3 (localhost:1433) | Fuente operacional, Staging y DW            |
| SSMS                         | 22.1.0                                                 | Administración                              |
| Visual Studio Community 2026 | 18.10.3 + SSIS Projects 17.0.1016.0                    | Proyecto SSIS                               |
| DTExec                       | 17.0 (carpeta 170)                                     | Ejecución de paquetes por línea de comandos |
| KNIME Analytics Platform     | 5.12.0                                                 | Extracción y calidad de datos               |
| Power BI Desktop             | 2.160.1233.0 (Microsoft Store)                         | Dashboard                                   |
| Python                       | 3.10.11 / 3.13.15 / 3.14.6                             | K-Means y API (entornos virtuales con 3.13) |
| Flutter / Dart               | 3.47.5 / 3.13.4                                        | Aplicación                                  |
| Android Studio               | 2026.1                                                 | Emulador                                    |
| Docker Desktop               | 4.78.0 (engine 29.5.3)                                 | Candidato para ejecutar Odoo 16             |
| Git / Gitleaks               | 2.52.0 / 8.30.1                                        | Versionado y detección de secretos          |
| ODBC Driver for SQL Server   | 17 y 18                                                | Conexión desde Python y KNIME               |
| Cultura del sistema          | en-US (separador decimal punto)                        | Coincide con el formato de los CSV          |

Observaciones:

- El servicio local PostgreSQL 18 no forma parte de la solución. PostgreSQL solo será el motor interno de Odoo.
- El catálogo SSISDB aún no existe; su uso se decide en la Fase 5.
- Python 3.10 llegó a fin de soporte en octubre de 2026; ml/ y api/ usarán Python 3.13 en entornos virtuales.

## Análisis del módulo SmartCommerce 360 V4

- Nombre técnico: smartcommerce360. Versión 16.0.4.0.0. Depende solo de base.
- Modelos: smartcommerce.cliente, categoria, producto, sucursal, inventario, venta, detalle y el asistente transitorio smartcommerce.generator.
- Semilla fija 3602026. El generador es idempotente: no duplica registros y se detiene si detecta datos modificados o adicionales.
- Solo los administradores pueden generar datos.
- El paquete incluye ventas_postgresql.sql, que se conserva en fuentes/ pero NO se ejecuta.

### Servicio de extracción

- Método y ruta: GET /smartcommerce/api/{entidad}
- Entidades: clientes, categorias, productos, sucursales, inventario, ventas, detalles.
- Parámetros: offset (>= 0, por defecto 0) y limit (1 a 2000, por defecto 1000). Orden por id ascendente.
- Autenticación: sesión de Odoo (auth=user). Se obtiene la cookie session_id con /web/session/authenticate.
- Respuesta: {"total": n, "offset": o, "limit": l, "data": [ ... ]}
- Errores: 404 entidad desconocida, 400 parámetros inválidos.
- La entidad detalles incluye costo_unitario.

### Volúmenes y claves de negocio

| Fuente     | Entidad           | Registros | Identificadores           |
| ---------- | ----------------- | --------- | ------------------------- |
| Odoo       | Clientes          | 500       | C0001 a C0500             |
| Odoo       | Categorías        | 10        | CAT01 a CAT10             |
| Odoo       | Productos         | 100       | P001 a P100               |
| Odoo       | Sucursales        | 4         | S01 a S04                 |
| Odoo       | Inventario        | 400       | id_producto + id_sucursal |
| Odoo       | Ventas            | 3.000     | prefijo OV                |
| Odoo       | Detalles          | 9.000     | prefijo OD                |
| SQL Server | Ventas            | 2.000     | prefijo SV                |
| SQL Server | Detalles          | 6.000     | prefijo SD                |
| CSV        | Ventas históricas | 5.000     | prefijos HV / HD          |
| CSV        | Tendencias        | 50        | T001 a T048               |
|            | Total             | 26.064    |                           |

Rango de fechas de ventas: 2025-12-01 a 2026-11-30. Tendencias: 2026-09-01 a 2026-09-30.

### Calidad esperada (hipótesis que se valida en la Fase 3)

Las reglas de KNIME serán generales (tipos, rangos, existencia de claves); estos valores solo sirven para comprobar el resultado.

ventas_historicas.csv:

| Concepto                             | Cantidad |
| ------------------------------------ | -------- |
| Extraídas                            | 5.000    |
| Duplicados por id_detalle            | 100      |
| Corregidos (espacios en id_producto) | 400      |
| Rechazados: fecha inexistente        | 75       |
| Rechazados: cantidad negativa        | 75       |
| Rechazados: producto inexistente     | 50       |
| Rechazados: descuento fuera de 0 a 1 | 50       |
| Válidos (incluye corregidos)         | 4.650    |

tendencias.csv:

| Concepto                             | Cantidad                                   |
| ------------------------------------ | ------------------------------------------ |
| Extraídas                            | 50                                         |
| Duplicados por id_tendencia          | 2                                          |
| Corregidos (espacios en id_producto) | 2                                          |
| Rechazados: producto inexistente     | 2                                          |
| Rechazados: factor fuera de rango    | 2                                          |
| Justificación vacía                  | 2 (decisión en Fase 3: imputar o rechazar) |

### Resultados esperados en el DW

| Indicador                                       | Valor esperado                                     |
| ----------------------------------------------- | -------------------------------------------------- |
| Líneas en Fact_Ventas                           | 19.650 (9.000 Odoo + 6.000 SQL Server + 4.650 CSV) |
| Ventas distintas (sistema de origen + id_venta) | 9.650                                              |
| Clientes con compras                            | 500                                                |

## Decisiones

- Bases de datos: SC360_Operacional, SC360_Staging y SC360_DW.
- fuentes/ es inmutable y se verifica con scripts/hash_fuentes.ps1 -Verificar.
- Las credenciales van solo en .env (ignorado por git); .env.example documenta las variables.

## Criterios de cierre

- [x] Herramientas verificadas
- [x] Módulo analizado y copiado con verificación SHA256
- [x] Estructura, manifiesto de hashes y repositorio git creados
- [x] Definir dónde se ejecuta Odoo 16: Docker Desktop (odoo:16.0 y postgres:15), decidido al inicio de la Fase 1; ver docs/01_fase1_odoo.md
