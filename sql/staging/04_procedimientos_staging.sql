-- SmartCommerce 360 - Staging: duplicados, limpieza y control de calidad
-- Uso: sqlcmd -S localhost -E -i sql/staging/04_procedimientos_staging.sql -v DB="SC360_Staging" ETL_USER="sc360_etl"
USE [$(DB)];
GO
IF OBJECT_ID(N'stg.duplicados', N'U') IS NULL
CREATE TABLE stg.duplicados (
    id_duplicado     int IDENTITY(1,1) NOT NULL CONSTRAINT PK_stg_duplicados PRIMARY KEY,
    fuente           varchar(40)    NOT NULL,
    clave_negocio    varchar(40)    NOT NULL,
    datos_originales nvarchar(1000) NULL,
    fecha_extraccion datetime2(0)   NOT NULL CONSTRAINT DF_stg_duplicados_fe DEFAULT SYSDATETIME()
);
GO
CREATE OR ALTER VIEW stg.v_conteos AS
SELECT 'odoo_clientes' AS tabla, COUNT(*) AS registros FROM stg.odoo_clientes
UNION ALL SELECT 'odoo_categorias', COUNT(*) FROM stg.odoo_categorias
UNION ALL SELECT 'odoo_productos', COUNT(*) FROM stg.odoo_productos
UNION ALL SELECT 'odoo_sucursales', COUNT(*) FROM stg.odoo_sucursales
UNION ALL SELECT 'odoo_inventario', COUNT(*) FROM stg.odoo_inventario
UNION ALL SELECT 'odoo_ventas', COUNT(*) FROM stg.odoo_ventas
UNION ALL SELECT 'odoo_detalles', COUNT(*) FROM stg.odoo_detalles
UNION ALL SELECT 'csv_ventas_historicas', COUNT(*) FROM stg.csv_ventas_historicas
UNION ALL SELECT 'csv_tendencias', COUNT(*) FROM stg.csv_tendencias
UNION ALL SELECT 'rechazos', COUNT(*) FROM stg.rechazos
UNION ALL SELECT 'duplicados', COUNT(*) FROM stg.duplicados;
GO
-- Vacía la instantánea anterior. control_calidad conserva el histórico de ejecuciones.
CREATE OR ALTER PROCEDURE stg.usp_limpiar_staging
AS
BEGIN
    SET NOCOUNT ON;
    DELETE FROM stg.duplicados;
    DELETE FROM stg.rechazos;
    DELETE FROM stg.csv_tendencias;
    DELETE FROM stg.csv_ventas_historicas;
    DELETE FROM stg.odoo_detalles;
    DELETE FROM stg.odoo_ventas;
    DELETE FROM stg.odoo_inventario;
    DELETE FROM stg.odoo_productos;
    DELETE FROM stg.odoo_categorias;
    DELETE FROM stg.odoo_sucursales;
    DELETE FROM stg.odoo_clientes;
END
GO
-- Registra los conteos de calidad de la ejecución actual. Cada fila extraída termina
-- exactamente en uno de tres destinos: válida (staging), rechazada o duplicada.
-- Los registros corregidos que superan las validaciones cuentan como válidos.
CREATE OR ALTER PROCEDURE stg.usp_registrar_control
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @ejecucion varchar(40) = CONCAT('KNIME-', FORMAT(SYSDATETIME(), 'yyyyMMdd-HHmmss'));
    WITH fuentes AS (
        SELECT 'odoo_clientes' AS fuente, (SELECT COUNT(*) FROM stg.odoo_clientes) AS validos, 0 AS corregidos
        UNION ALL SELECT 'odoo_categorias', (SELECT COUNT(*) FROM stg.odoo_categorias), 0
        UNION ALL SELECT 'odoo_productos', (SELECT COUNT(*) FROM stg.odoo_productos), 0
        UNION ALL SELECT 'odoo_sucursales', (SELECT COUNT(*) FROM stg.odoo_sucursales), 0
        UNION ALL SELECT 'odoo_inventario', (SELECT COUNT(*) FROM stg.odoo_inventario), 0
        UNION ALL SELECT 'odoo_ventas', (SELECT COUNT(*) FROM stg.odoo_ventas), 0
        UNION ALL SELECT 'odoo_detalles', (SELECT COUNT(*) FROM stg.odoo_detalles), 0
        UNION ALL SELECT 'ventas_historicas.csv', (SELECT COUNT(*) FROM stg.csv_ventas_historicas), (SELECT COUNT(*) FROM stg.csv_ventas_historicas WHERE registro_corregido = 1)
        UNION ALL SELECT 'tendencias.csv', (SELECT COUNT(*) FROM stg.csv_tendencias), (SELECT COUNT(*) FROM stg.csv_tendencias WHERE registro_corregido = 1)
    )
    INSERT INTO stg.control_calidad (id_ejecucion, fuente, extraidos, duplicados, corregidos, rechazados, validos, cargados)
    SELECT @ejecucion, f.fuente,
           f.validos + ISNULL(r.n, 0) + ISNULL(d.n, 0),
           ISNULL(d.n, 0), f.corregidos, ISNULL(r.n, 0), f.validos, f.validos
    FROM fuentes f
    LEFT JOIN (SELECT fuente, COUNT(*) AS n FROM stg.rechazos GROUP BY fuente) r ON r.fuente = f.fuente
    LEFT JOIN (SELECT fuente, COUNT(*) AS n FROM stg.duplicados GROUP BY fuente) d ON d.fuente = f.fuente;

    SELECT fuente, extraidos, duplicados, corregidos, rechazados, validos, cargados
    FROM stg.control_calidad WHERE id_ejecucion = @ejecucion ORDER BY fuente;
END
GO
GRANT EXECUTE ON OBJECT::stg.usp_limpiar_staging TO [$(ETL_USER)];
GRANT EXECUTE ON OBJECT::stg.usp_registrar_control TO [$(ETL_USER)];
GO
PRINT 'Procedimientos de staging listos.';
