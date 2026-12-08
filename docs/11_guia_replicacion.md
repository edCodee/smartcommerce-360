# Guía de replicación desde cero

Fecha: 2026-12-08

Esta guía permite reproducir SmartCommerce 360 en un equipo con Windows, desde la clonación del repositorio hasta la verificación integral. Todos los pasos automatizados son scripts de PowerShell 7; los pocos pasos manuales se indican expresamente.

## 1. Requisitos

Versiones verificadas en el equipo de desarrollo. Versiones iguales o posteriores deberían funcionar; si se usa otra versión mayor, ejecutar la verificación integral (sección 6) para confirmarlo.

| Programa                     | Versión verificada                                             | Uso en el proyecto                                                       |
| ---------------------------- | -------------------------------------------------------------- | ------------------------------------------------------------------------ |
| Windows                      | 11 Home                                                        | Sistema operativo                                                        |
| PowerShell                   | 7.6                                                            | Todos los scripts (los bloques usan sintaxis de PowerShell 7)            |
| Git                          | 2.52                                                           | Clonación y control de versiones                                         |
| Docker Desktop               | 4.78                                                           | Odoo 16 y PostgreSQL 15 (motor interno de Odoo)                          |
| SQL Server                   | 2025 Developer, instancia predeterminada                       | Base operacional, staging y Data Warehouse                               |
| SQL Server Management Studio | 22                                                             | Consulta opcional de las bases                                           |
| ODBC Driver for SQL Server   | 18                                                             | sqlcmd, Python (pyodbc) y la API                                         |
| OLE DB Driver for SQL Server | 19                                                             | Conexiones del paquete SSIS                                              |
| Visual Studio Community      | 2026 con la extensión SQL Server Integration Services Projects | Proyecto SSIS y DTExec                                                   |
| KNIME Analytics Platform     | 5.12 con el controlador JDBC de Microsoft SQL Server           | Flujo ETL del staging                                                    |
| Power BI Desktop             | 2.160                                                          | Dashboard (.pbip y .pbix)                                                |
| Python                       | 3.13 (lanzador py)                                             | K-Means y API REST (entornos virtuales propios)                          |
| Flutter                      | 3.47 (Dart 3.13)                                               | Aplicación; se ejecuta en Edge, Chrome, Windows o un emulador de Android |
| Android Studio               | 2026.1 (opcional)                                              | Emulador de Android                                                      |
| Gitleaks y GitHub CLI        | 8.30 y 2.103 (opcionales)                                      | Detección de secretos y tablero del proyecto                             |

Equipo recomendado: 16 GB de RAM y 10 GB libres en disco.

## 2. Preparación del equipo

1. SQL Server con autenticación de Windows para el usuario actual y en modo mixto (SQL Server y Windows), porque el ETL y la API usan logins SQL de mínimo privilegio.
2. Docker Desktop abierto antes de los pasos de Odoo.
3. En KNIME: instalar la extensión del controlador JDBC de Microsoft SQL Server (File, Install KNIME Extensions).
4. En Visual Studio: instalar la extensión SQL Server Integration Services Projects (aporta DTExec y el diseñador de paquetes).
5. Flutter en el PATH (comprobar con flutter doctor).

## 3. Clonación y configuración

1. Clonar: git clone https://github.com/edCodee/smartcommerce-360 C:\dev\smartcommerce-360
2. Preparar el entorno: pwsh scripts/00_preparar_entorno.ps1. Crea el archivo .env a partir de .env.example, genera las contraseñas (nunca se publican), verifica con SHA256 que las fuentes originales estén intactas y define la variable de usuario SC360_RAIZ que lee KNIME.
3. Las rutas no están fijas en el código: todos los scripts se ubican a partir de su propia carpeta y de SC360_RAIZ.

## 4. Orden de ejecución

Orden tomado del README. Los pasos manuales se describen en la sección 5.

| Paso | Comando                                                                    | Resultado                                                                                                                                                                   |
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
| 0    | Entorno y organización                                                     | Completa                                                                                                                                                                    |
| 1    | Odoo 16, módulo y servicios                                                | Completa                                                                                                                                                                    |
| 2    | SQL Server operacional, CSV y correspondencia de claves                    | Completa                                                                                                                                                                    |
| 3    | Staging y KNIME                                                            | Completa                                                                                                                                                                    |
| 4    | Data Warehouse                                                             | Completa                                                                                                                                                                    |
| 5    | SSIS, calidad y carga incremental                                          | Completa                                                                                                                                                                    |
| 6    | Procedimientos almacenados                                                 | Completa                                                                                                                                                                    |
| 7    | Power BI                                                                   | Completa                                                                                                                                                                    |
| 8    | K-Means                                                                    | Completa                                                                                                                                                                    |
| 9    | API REST                                                                   | Completa                                                                                                                                                                    |
| 10   | Flutter                                                                    | Completa                                                                                                                                                                    |
| 11   | Documentación final y versión base                                         | En curso                                                                                                                                                                    |

## 5. Pasos manuales

| Momento                     | Paso                           | Detalle                                                                                                                                                                                                         |
| --------------------------- | ------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Después de levantar Odoo    | Generar los datos del módulo   | En Odoo (http://127.0.0.1:8069), menú Generador de datos, acción Autogenerar datos (semilla 3602026). Luego verificar con 02_verificar_api_odoo.ps1: 500 clientes, 100 productos, 3.000 ventas y 9.000 detalles |
| Después de crear el staging | Ejecutar el flujo KNIME        | Importar knime/SC360_ETL.knwf, ejecutar Reset y Execute all dos veces y luego verificar con 06_verificar_etl_knime.ps1. El flujo lee la configuración de SC360_RAIZ y .env, sin contraseñas guardadas           |
| Después de las vistas bi    | Actualizar Power BI            | Abrir powerbi/SC360_Dashboard.pbip (o el .pbix), revisar los parámetros Servidor y BaseDatos y pulsar Actualizar. Credenciales: Windows, usuario actual                                                         |
| Opcional                    | Abrir el proyecto SSIS         | ssis/SC360_SSIS.sln en Visual Studio y ejecutar con F5; el script 09_ssis.ps1 ejecuta el mismo paquete con DTExec                                                                                               |
| Opcional                    | Ejecutar la app en el emulador | Arrancar el emulador y ejecutar flutter run -d ID desde app/ (ver problemas conocidos si aparece offline)                                                                                                       |

## 6. Verificación de la réplica

1. Verificación integral: pwsh scripts/16_verificar_todo.ps1 (1 a 10 minutos). Debe terminar con RESULTADO: TODO OK.
2. Auditoría del repositorio: pwsh scripts/15_auditoria.ps1. No debe haber fallas.

Valores de referencia que deben coincidir:

| Indicador                     | Valor                                                                         |
| ----------------------------- | ----------------------------------------------------------------------------- |
| Líneas de venta en el DW      | 19.650 (Odoo 9.000, SQL Server 6.000, CSV 4.650)                              |
| Ventas distintas              | 9.650                                                                         |
| Ingresos netos                | 39.246.958,88                                                                 |
| Margen comercial              | 11.672.936,93                                                                 |
| Unidades vendidas             | 58.679                                                                        |
| Clientes con compras          | 500                                                                           |
| Ingresos de la sucursal Quito | 10.056.882,31 (2.438 ventas)                                                  |
| Producto con más ingresos     | P100 con 860.612,86                                                           |
| Calidad del histórico         | 5.000 leídos, 100 duplicados, 400 corregidos, 250 rechazados, 4.650 válidos   |
| Calidad de tendencias         | 50 leídas, 2 duplicadas, 4 corregidas, 4 rechazadas, 44 válidas               |
| K-Means                       | k = 3, 500 clientes, Silhouette 0,309444, reproducible con la semilla 3602026 |

## 7. Problemas conocidos y soluciones

| Síntoma                                         | Causa                                                | Solución                                                                                                                         |
| ----------------------------------------------- | ---------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| Cada petición a Odoo tarda unos 21 segundos     | En Windows, localhost resuelve primero a IPv6 (::1)  | Usar 127.0.0.1 (ya configurado en ODOO_URL)                                                                                      |
| El puerto 8069 está ocupado                     | Otro Odoo en el equipo                               | Detener el otro contenedor o cambiar ODOO_PORT en .env                                                                           |
| La primera carga de Odoo es lenta               | Compilación inicial de recursos                      | Esperar; las cargas siguientes son rápidas                                                                                       |
| No existe el modo batch de KNIME                | El Batch Executor se retiró desde KNIME 5.9          | Ejecutar el flujo desde la interfaz y verificar con 06_verificar_etl_knime.ps1                                                   |
| KNIME no encuentra el controlador de SQL Server | Falta la extensión JDBC                              | Instalarla desde File, Install KNIME Extensions                                                                                  |
| sqlcmd rechaza el certificado del servidor      | ODBC 18 cifra por defecto                            | Los scripts agregan -C (TrustServerCertificate) automáticamente                                                                  |
| Regenerar el paquete SSIS falla en PowerShell 7 | El modelo de objetos de SSIS requiere .NET Framework | La opción -Generar de 09_ssis.ps1 usa Windows PowerShell 5.1; la ejecución normal no lo necesita                                 |
| Power BI pide credenciales                      | Primera conexión al servidor                         | Elegir Windows y el usuario actual                                                                                               |
| El puerto 8000 está ocupado                     | Una API anterior sigue abierta                       | Cerrar esa ventana (Ctrl + C); 16_verificar_todo.ps1 la detiene automáticamente                                                  |
| Windows pregunta si se permite Python           | La API escucha en 0.0.0.0 para el emulador           | Permitir en redes privadas                                                                                                       |
| La app muestra Sin conexión con la API          | La API no está iniciada o la URL no corresponde      | pwsh scripts/13_api.ps1 -Iniciar; en el emulador la URL es 10.0.2.2                                                              |
| El emulador aparece como offline                | Instantánea de arranque dañada                       | adb -s emulator-5554 emu kill, adb kill-server, adb start-server y arranque sin instantánea (emulator -avd ID -no-snapshot-load) |
| No hay Chrome                                   | Flutter web necesita un navegador                    | Usar Edge: -Dispositivo edge                                                                                                     |
| Las tablas de los .md se ven desalineadas       | Edición manual                                       | pwsh scripts/formatear_md.ps1                                                                                                    |

## 8. Tiempos aproximados

| Etapa                                               | Tiempo                    |
| --------------------------------------------------- | ------------------------- |
| Instalación de programas (sección 1)                | 1 a 2 horas, una sola vez |
| Clonación, entorno y Odoo con datos                 | 10 a 15 minutos           |
| Base operacional, staging y KNIME                   | 10 minutos                |
| Data Warehouse, SSIS y procedimientos               | 5 minutos                 |
| Power BI                                            | 5 minutos                 |
| K-Means, API y Flutter (primera vez, con descargas) | 10 minutos                |
| Verificación integral                               | 1 a 10 minutos            |

## 9. Referencia de scripts

Tabla generada a partir de la cabecera de cada script.

| Script                       | Descripcion                                                                                 | Uso                                                                                            |     | --- | --- | --- |
| 00_preparar_entorno.ps1      | Prepara el entorno local después de clonar o actualizar el repositorio.                     | pwsh scripts/00_preparar_entorno.ps1                                                           |     |     |     |     |
| 01_odoo_levantar.ps1         | Fase 1 - Odoo 16 en Docker (PostgreSQL solo como motor interno).                            | pwsh scripts/01_odoo_levantar.ps1                                                              |     |     |     |     |
| 02_verificar_api_odoo.ps1    | Verifica los servicios REST del módulo SmartCommerce 360 en Odoo 16:                        | pwsh scripts/02_verificar_api_odoo.ps1 [-Limite 2000]                                          |     |     |     |     |
| 03_sqlserver_operacional.ps1 | Fase 2 - Fuente operacional independiente en SQL Server.                                    | pwsh scripts/03_sqlserver_operacional.ps1 [-Recrear]                                           |     |     |     |     |
| 04_perfilar_fuentes.ps1      | Fase 2 - Perfilado de los CSV originales y correspondencia de claves entre fuentes.         | pwsh scripts/04_perfilar_fuentes.ps1                                                           |     |     |     |     |
| 05_staging.ps1               | Fase 3 - Staging Area en SQL Server (salida de KNIME, entrada de SSIS).                     | pwsh scripts/05_staging.ps1                                                                    |     |     |     |     |
| 06_verificar_etl_knime.ps1   | Fase 3 - Verifica el ETL de KNIME a partir de control_calidad y exporta los CSV procesados. | pwsh scripts/06_verificar_etl_knime.ps1 [-SinExportar]                                         |     |     |     |     |
| 07_data_warehouse.ps1        | Fase 4 - Data Warehouse dimensional en SQL Server.                                          | pwsh scripts/07_data_warehouse.ps1 [-Recrear] [-FechaInicio 2025-01-01] [-FechaFin 2027-12-31] |     |     |     |     |
| 08_integracion_dw.ps1        | Fase 5 - Integración del DW que orquesta SSIS (esquema etl).                                | pwsh scripts/08_integracion_dw.ps1 [-Probar]                                                   |     |     |     |     |
| 09_ssis.ps1                  | Fase 5 - Paquete SSIS SC360_Carga_DW: generación opcional y ejecución con dtexec.           | pwsh scripts/09_ssis.ps1                                                                       |     |     |     |     |
| 10_procedimientos.ps1        | Fase 6 - Procedimientos almacenados parametrizados (esquema rpt del DW).                    | pwsh scripts/10_procedimientos.ps1                                                             |     |     |     |     |
| 11_demo_actualizacion.ps1    | Fase 7 - Demostración de actualización del dashboard.                                       | pwsh scripts/11_demo_actualizacion.ps1 -Agregar \| -Revertir                                   |     |     |     |     |
| 12_kmeans.ps1                | Fase 8 - Segmentación de clientes con K-Means.                                              | pwsh scripts/12_kmeans.ps1 [-Reinstalar]                                                       |     |     |     |     |
| 13_api.ps1                   | Fase 9 - API REST (FastAPI) sobre el DW y la segmentación K-Means.                          | pwsh scripts/13_api.ps1 [-Iniciar] [-Reinstalar]                                               |     |     |     |     |
| 14_flutter.ps1               | Fase 10 - Aplicación Flutter (app/) que consume la API REST.                                | pwsh scripts/14_flutter.ps1 [-Ejecutar] [-Dispositivo chrome]                                  |     |     |     |     |
| 15_auditoria.ps1             | Fase 11 - Auditoría de entregables e higiene del repositorio.                               | pwsh scripts/15_auditoria.ps1                                                                  |     |     |     |     |
| 16_verificar_todo.ps1        | Fase 11 - Verificación integral de extremo a extremo.                                       | pwsh scripts/16_verificar_todo.ps1 [-OmitirFlutter]                                            |     |     |     |     |
