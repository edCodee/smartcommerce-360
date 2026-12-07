# SmartCommerce 360 - Plataforma integral de inteligencia comercial

Integración de Sistemas - Examen supletorio, Etapa 1.

## Arquitectura

- Odoo 16 (API REST de sesión) y CSV -> KNIME -> Staging en SQL Server -> SSIS
- SQL Server operacional -> SSIS
- SSIS -> Data Warehouse en SQL Server -> Power BI y Python (K-Means)
- Data Warehouse + segmentación -> API REST -> Flutter

PostgreSQL se usa únicamente como motor interno de Odoo.

## Estructura

| Carpeta | Contenido |
|---|---|
| docs/ | Documentación por fase y guía de replicación desde cero |
| fuentes/ | Originales intactos: módulo Odoo y archivos generados (solo lectura) |
| odoo/ | Configuración de Odoo 16 (sin secretos) |
| sql/ | Scripts: operacional, staging, dw, procedimientos |
| knime/ | Workflows KNIME exportados |
| ssis/ | Proyecto SSIS |
| datos/ | CSV procesados y registros rechazados |
| powerbi/ | Dashboard .pbix |
| ml/ | Segmentación K-Means en Python |
| api/ | API REST |
| app/ | Aplicación Flutter |
| scripts/ | Utilidades PowerShell 7 |
| evidencias/ | Evidencias por fase |

## Estado de fases

| Fase | Contenido | Estado |
|---|---|---|
| 0 | Entorno y organización | Completa |
| 1 | Odoo 16, módulo y servicios | Pendiente |
| 2 | SQL Server operacional, CSV y correspondencia de claves | Pendiente |
| 3 | Staging y KNIME | Pendiente |
| 4 | Data Warehouse | Pendiente |
| 5 | SSIS, calidad y carga incremental | Pendiente |
| 6 | Procedimientos almacenados | Pendiente |
| 7 | Power BI | Pendiente |
| 8 | K-Means | Pendiente |
| 9 | API REST | Pendiente |
| 10 | Flutter | Pendiente |
| 11 | Documentación final y versión base | Pendiente |

## Reglas del repositorio

- fuentes/ es de solo lectura. Verificación: pwsh scripts/hash_fuentes.ps1 -Verificar
- Ninguna credencial en el código: copiar .env.example como .env y completarlo.
- Cada fase se documenta en docs/.
