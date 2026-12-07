-- SmartCommerce 360 - Login de ETL con mínimo privilegio sobre Staging
-- La contraseña NO va en el archivo: sqlcmd la toma de la variable de entorno SC360_ETL_PASSWORD.
-- Uso: $env:SC360_ETL_PASSWORD='...'; sqlcmd -S localhost -E -i sql/staging/02_seguridad_etl.sql -v DB="SC360_Staging" ETL_USER="sc360_etl"
IF SUSER_ID(N'$(ETL_USER)') IS NULL
BEGIN
    CREATE LOGIN [$(ETL_USER)] WITH PASSWORD = N'$(SC360_ETL_PASSWORD)', CHECK_POLICY = ON, CHECK_EXPIRATION = OFF, DEFAULT_DATABASE = [$(DB)];
    PRINT 'Login $(ETL_USER) creado.';
END
ELSE
BEGIN
    ALTER LOGIN [$(ETL_USER)] WITH PASSWORD = N'$(SC360_ETL_PASSWORD)';
    ALTER LOGIN [$(ETL_USER)] ENABLE;
    PRINT 'Login $(ETL_USER) sincronizado con .env.';
END
GO
USE [$(DB)];
GO
IF USER_ID(N'$(ETL_USER)') IS NULL CREATE USER [$(ETL_USER)] FOR LOGIN [$(ETL_USER)] WITH DEFAULT_SCHEMA = stg;
ALTER ROLE db_datareader ADD MEMBER [$(ETL_USER)];
ALTER ROLE db_datawriter ADD MEMBER [$(ETL_USER)];
GO
PRINT 'Permisos: lectura y escritura solo en $(DB).';
