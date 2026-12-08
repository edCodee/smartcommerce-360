-- SmartCommerce 360 - Login de solo lectura para la API REST
-- La contraseña NO va en el archivo: sqlcmd la toma de la variable de entorno SC360_API_PASSWORD.
-- Permisos mínimos: lectura de las vistas bi y ml y ejecución de los procedimientos rpt (sin acceso a dw ni a otras bases).
-- Uso: $env:SC360_API_PASSWORD='...'; sqlcmd -S localhost -E -I -i sql/api/01_seguridad_api.sql -v DB="SC360_DW" API_USER="sc360_api"
IF SUSER_ID(N'$(API_USER)') IS NULL
BEGIN
    CREATE LOGIN [$(API_USER)] WITH PASSWORD = N'$(SC360_API_PASSWORD)', CHECK_POLICY = ON, CHECK_EXPIRATION = OFF, DEFAULT_DATABASE = [$(DB)];
    PRINT 'Login $(API_USER) creado.';
END
ELSE
BEGIN
    ALTER LOGIN [$(API_USER)] WITH PASSWORD = N'$(SC360_API_PASSWORD)';
    ALTER LOGIN [$(API_USER)] ENABLE;
    PRINT 'Login $(API_USER) sincronizado con .env.';
END
GO
USE [$(DB)];
GO
IF USER_ID(N'$(API_USER)') IS NULL CREATE USER [$(API_USER)] FOR LOGIN [$(API_USER)];
GRANT SELECT ON SCHEMA::bi TO [$(API_USER)];
GRANT SELECT ON SCHEMA::ml TO [$(API_USER)];
GRANT EXECUTE ON SCHEMA::rpt TO [$(API_USER)];
GO
PRINT 'Permisos de la API: SELECT en bi y ml, EXECUTE en rpt.';
