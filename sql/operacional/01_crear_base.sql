-- SmartCommerce 360 - Base operacional independiente (fuente SQL Server)
-- Uso: sqlcmd -S localhost -E -i sql/operacional/01_crear_base.sql -v DB="SC360_Operacional"
-- En SSMS: activar el modo SQLCMD y declarar antes  :setvar DB SC360_Operacional
IF DB_ID(N'$(DB)') IS NULL
BEGIN
    CREATE DATABASE [$(DB)];
    PRINT 'Base $(DB) creada.';
END
ELSE
    PRINT 'Base $(DB) ya existe.';
GO
ALTER DATABASE [$(DB)] SET RECOVERY SIMPLE;
GO
