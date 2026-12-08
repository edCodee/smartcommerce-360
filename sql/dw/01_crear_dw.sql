-- SmartCommerce 360 - Data Warehouse: base y esquemas
-- Uso: sqlcmd -S localhost -E -I -i sql/dw/01_crear_dw.sql -v DB="SC360_DW"
-- dw  = modelo dimensional (dimensiones y hechos)
-- ctl = control y trazabilidad del ETL
IF DB_ID(N'$(DB)') IS NULL
BEGIN
    CREATE DATABASE [$(DB)];
    PRINT 'Base $(DB) creada.';
END
GO
ALTER DATABASE [$(DB)] SET RECOVERY SIMPLE;
GO
USE [$(DB)];
GO
IF SCHEMA_ID(N'dw') IS NULL EXEC (N'CREATE SCHEMA dw');
IF SCHEMA_ID(N'ctl') IS NULL EXEC (N'CREATE SCHEMA ctl');
GO
PRINT 'Esquemas dw y ctl listos.';
