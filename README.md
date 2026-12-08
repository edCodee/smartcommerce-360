# SmartCommerce 360

> **Para replicar el proyecto desde cero: [docs/11_guia_replicacion.md](docs/11_guia_replicacion.md)**

Plataforma integral de inteligencia comercial que integra Odoo 16, una base operacional en SQL Server y archivos CSV históricos en un Data Warehouse, con dashboard en Power BI, segmentación de clientes con K-Means, API REST y aplicación Flutter.

Proyecto académico de Integración de Sistemas (octavo semestre).

## Arquitectura

- Odoo 16 (API con sesión) y archivos CSV -> KNIME -> Staging en SQL Server -> SSIS
- SQL Server operacional -> SSIS
- SSIS -> Data Warehouse en SQL Server -> Power BI y Python (K-Means)
- Data Warehouse + segmentación -> API REST -> Flutter

PostgreSQL se usa únicamente como motor interno de Odoo.

## Requisitos

| Herramienta                                              | Versión usada | Necesaria desde  |
| -------------------------------------------------------- | ------------- | ---------------- |
| Windows 10/11 con PowerShell 7                           | 7.6           | Fase 0           |
| Git                                                      | 2.52          | Fase 0           |
| Docker Desktop                                           | 4.78          | Fase 1 (Odoo 16) |
| SQL Server Developer + SSMS                              | 2025 / 22     | Fase 2           |
| KNIME Analytics Platform                                 | 5.12          | Fase 3           |
| Visual Studio + SQL Server Integration Services Projects | 2026 / 17.0   | Fase 5           |
| Power BI Desktop                                         | 2.160         | Fase 7           |
| Python                                                   | 3.13          | Fase 8           |
| Flutter                                                  | 3.47          | Fase 10          |

## Inicio rápido

En PowerShell 7, con Docker Desktop abierto y el puerto 8069 libre:

```powershell
& { $d = 'C:\dev\smartcommerce-360'; git clone https://github.com/edCodee/smartcommerce-360.git $d; if ($LASTEXITCODE -ne 0) { return }; Set-Location $d; pwsh -NoProfile -ExecutionPolicy Bypass -File scripts/00_preparar_entorno.ps1; if ($LASTEXITCODE -ne 0) { return }; pwsh -NoProfile -ExecutionPolicy Bypass -File scripts/01_odoo_levantar.ps1 }
```

Después:

1. Ver la contraseña del administrador: `Select-String -Path .env -Pattern '^ODOO_PASSWORD'`
2. Abrir http://127.0.0.1:8069 con el usuario `admin`.
3. Ir a SmartCommerce 360 > Generador de datos > Autogenerar datos. La semilla es fija, así que todos obtienen exactamente los mismos datos. Los archivos generados (CSV y SQL) ya están versionados en fuentes/generados.

## Workflow de KNIME

Requisitos: KNIME 5.12 con la extensión *KNIME Microsoft JDBC Driver For SQL Server*, y haber ejecutado los pasos 1 a 7 del orden de ejecución.

1. Ejecutar `pwsh scripts/00_preparar_entorno.ps1`: define la variable de usuario SC360_RAIZ, que el workflow usa para encontrar el proyecto. Reiniciar KNIME después.
2. En KNIME, arrastrar `knime/SC360_ETL.knwf` al *Local space*, o usar Import.
3. Abrir el workflow y ejecutar todo (Execute all). Lee las credenciales desde `.env` en cada ejecución; el workflow no guarda contraseñas.

## Actualizar

```powershell
& { Set-Location 'C:\dev\smartcommerce-360'; pwsh -NoProfile -ExecutionPolicy Bypass -File scripts/actualizar.ps1 }
```

## Orden de ejecución

| Paso | Comando                                                                    | Qué hace                                                                                                                                                                    |
| ---- | -------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1    | pwsh scripts/00_preparar_entorno.ps1                                       | Crea o completa .env y verifica la integridad de fuentes/                                                                                                                   |
| 2    | pwsh scripts/01_odoo_levantar.ps1                                          | Levanta Odoo 16 en Docker, crea la base e instala el módulo                                                                                                                 |
| 3    | Manual en Odoo                                                             | Autogenerar datos y descargar el ZIP de fuentes                                                                                                                             |
| 4    | pwsh scripts/02_verificar_api_odoo.ps1                                     | Verifica autenticación, paginación, totales, claves, integridad y errores de la API                                                                                         |
| 5    | pwsh scripts/03_sqlserver_operacional.ps1                                  | Crea SC360_Operacional y ejecuta el script generado por Odoo sin modificarlo                                                                                                |
| 6    | pwsh scripts/04_perfilar_fuentes.ps1                                       | Perfila los CSV y verifica la correspondencia de claves entre fuentes                                                                                                       |
| 7    | pwsh scripts/05_staging.ps1                                                | Crea SC360_Staging (esquema stg) y el login de ETL con mínimo privilegio. La primera vez puede requerir PowerShell como administrador para habilitar la autenticación mixta |
| 8    | KNIME: abrir knime/SC360_ETL.knwf y ejecutar todo (Execute all)            | Extrae Odoo y los CSV, limpia, valida y carga la Staging Area                                                                                                               |
| 9    | pwsh scripts/06_verificar_etl_knime.ps1                                    | Verifica la ejecución de KNIME contra Odoo y los CSV, comprueba la reejecución y exporta los CSV procesados y rechazados                                                    |
| 10   | pwsh scripts/07_data_warehouse.ps1                                         | Crea SC360_DW (dimensiones, hechos, control del ETL y Dim_Fecha) y verifica estructura, fórmulas e integridad                                                               |
| 11   | pwsh scripts/08_integracion_dw.ps1                                         | Instala la integración del DW (esquema etl) que orquesta SSIS; con -Probar la simula dos veces, la verifica y deja el DW vacío                                              |
| 12   | pwsh scripts/09_ssis.ps1 -Ejecuciones 2                                    | Ejecuta el paquete SSIS con dtexec (carga inicial e incremental) y verifica el DW contra las fuentes; -Generar recrea el paquete                                            |
| 13   | pwsh scripts/10_procedimientos.ps1                                         | Instala los procedimientos rpt (ventas por rango, ranking de productos y comportamiento de clientes) y los valida contra el DW                                              |
| 14   | Power BI: abrir powerbi/SC360_Dashboard.pbix (o .pbip) y pulsar Actualizar | Dashboard conectado al DW; el proyecto PBIP se regenera con pwsh scripts/powerbi/generar_pbip.ps1                                                                           |
| 15   | pwsh scripts/11_demo_actualizacion.ps1 -Agregar, luego -Revertir           | Demostración: venta de prueba cargada por SSIS y reflejada en Power BI tras Actualizar                                                                                      |
| 16   | pwsh scripts/12_kmeans.ps1                                                 | Segmentación K-Means (3 clústeres, semilla fija) desde el DW; guarda los resultados en el esquema ml                                                                        |
| 17   | pwsh scripts/13_api.ps1                                                    | Prepara la API REST, sincroniza su login de solo lectura y prueba todos los servicios contra el DW                                                                          |
| 18   | pwsh scripts/13_api.ps1 -Iniciar                                           | Levanta la API en http://localhost:8000 (documentación en /docs)                                                                                                            |
| 19   | pwsh scripts/14_flutter.ps1                                                | Verifica la app Flutter: dependencias, análisis estático, pruebas y compilación web                                                                                         |
| 20   | pwsh scripts/14_flutter.ps1 -Ejecutar -Dispositivo edge                    | Ejecuta la app (edge, chrome, windows o id del emulador); levanta la API si no está activa                                                                                  |
| 21   | pwsh scripts/15_auditoria.ps1                                              | Audita los entregables, la ausencia de secretos y la higiene del repositorio                                                                                                |
| 22   | pwsh scripts/16_verificar_todo.ps1                                         | Verificación integral de extremo a extremo: Odoo, datos, KNIME, SSIS, procedimientos, actualización, API y Flutter                                                          |
| 23   | pwsh scripts/17_informe.ps1                                                | Genera el informe técnico (docs/informe_tecnico.md y .pdf) con los datos de docs/informe/portada.json                                                                       |

Esta tabla se completa en cada fase.

## Estructura

| Carpeta     | Contenido                                                            |
| ----------- | -------------------------------------------------------------------- |
| docs/       | Documentación por fase y guía de replicación desde cero              |
| fuentes/    | Originales intactos: módulo Odoo y archivos generados (solo lectura) |
| odoo/       | docker-compose de Odoo 16                                            |
| sql/        | Scripts: operacional, staging, dw, procedimientos                    |
| knime/      | Workflows KNIME exportados                                           |
| ssis/       | Proyecto SSIS                                                        |
| datos/      | CSV procesados y registros rechazados                                |
| powerbi/    | Dashboard .pbix                                                      |
| ml/         | Segmentación K-Means en Python                                       |
| api/        | API REST                                                             |
| app/        | Aplicación Flutter                                                   |
| scripts/    | Utilidades PowerShell 7                                              |
| evidencias/ | Evidencias por fase                                                  |

## Estado de fases

| Fase | Contenido                                               | Estado   |
| ---- | ------------------------------------------------------- | -------- |
| 0    | Entorno y organización                                  | Completa |
| 1    | Odoo 16, módulo y servicios                             | Completa |
| 2    | SQL Server operacional, CSV y correspondencia de claves | Completa |
| 3    | Staging y KNIME                                         | Completa |
| 4    | Data Warehouse                                          | Completa |
| 5    | SSIS, calidad y carga incremental                       | Completa |
| 6    | Procedimientos almacenados                              | Completa |
| 7    | Power BI                                                | Completa |
| 8    | K-Means                                                 | Completa |
| 9    | API REST                                                | Completa |
| 10   | Flutter                                                 | Completa |
| 11   | Documentación final y versión base                      | En curso |

## Notas

- Usar http://127.0.0.1:8069 y no localhost: en Windows, localhost resuelve primero a IPv6 y cada conexión tarda unos 20 segundos.
- fuentes/ es de solo lectura. Verificación: `pwsh scripts/hash_fuentes.ps1 -Verificar`
- Ninguna credencial va en el código; viven en .env, que genera scripts/00_preparar_entorno.ps1 y nunca se versiona.
- El módulo smartcommerce360 fue provisto por la asignatura (licencia LGPL-3).

## Documentación

| Documento                                                          | Contenido                                                                        |
| ------------------------------------------------------------------ | -------------------------------------------------------------------------------- |
| [docs/00_fase0_entorno.md](docs/00_fase0_entorno.md)               | Fase 0 - Verificación del entorno y organización                                 |
| [docs/01_fase1_odoo.md](docs/01_fase1_odoo.md)                     | Fase 1 - Odoo 16, módulo SmartCommerce 360 y servicios de extracción             |
| [docs/02_fase2_fuentes.md](docs/02_fase2_fuentes.md)               | Fase 2 - Fuente operacional SQL Server, archivos CSV y correspondencia de claves |
| [docs/03_fase3_knime_staging.md](docs/03_fase3_knime_staging.md)   | Fase 3 - Staging Area en SQL Server y ETL con KNIME                              |
| [docs/04_fase4_data_warehouse.md](docs/04_fase4_data_warehouse.md) | Fase 4 - Data Warehouse dimensional (SC360_DW)                                   |
| [docs/05_fase5_ssis.md](docs/05_fase5_ssis.md)                     | Fase 5 - SSIS: integración, calidad de datos y carga incremental                 |
| [docs/06_fase6_procedimientos.md](docs/06_fase6_procedimientos.md) | Fase 6 - Procedimientos almacenados parametrizados                               |
| [docs/07_fase7_power_bi.md](docs/07_fase7_power_bi.md)             | Fase 7 - Dashboard en Power BI                                                   |
| [docs/08_fase8_kmeans.md](docs/08_fase8_kmeans.md)                 | Fase 8 - Segmentación de clientes con K-Means                                    |
| [docs/09_fase9_api_rest.md](docs/09_fase9_api_rest.md)             | Fase 9 - API REST                                                                |
| [docs/10_fase10_flutter.md](docs/10_fase10_flutter.md)             | Fase 10 - Aplicación Flutter                                                     |
| [docs/11_guia_replicacion.md](docs/11_guia_replicacion.md)         | Guía de replicación desde cero                                                   |
| [docs/api/openapi.json](docs/api/openapi.json)                     | Contrato OpenAPI de la API REST                                                  |
| [docs/informe_tecnico.pdf](docs/informe_tecnico.pdf)               | Informe técnico (versión para entregar; fuente en docs/informe_tecnico.md)       |
