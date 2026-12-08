-- SmartCommerce 360 - Dimensiones (clave sustituta + clave de negocio original única)
-- SCD tipo 1: los atributos se sobrescriben; hash_atributos permite detectar cambios en la carga incremental.
-- Uso: sqlcmd -S localhost -E -I -i sql/dw/02_dimensiones.sql -v DB="SC360_DW"
USE [$(DB)];
GO
IF OBJECT_ID(N'dw.Dim_Cliente', N'U') IS NULL
CREATE TABLE dw.Dim_Cliente (
    sk_cliente          int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Dim_Cliente PRIMARY KEY,
    id_cliente          varchar(12)   NOT NULL CONSTRAINT UQ_Dim_Cliente_id UNIQUE,
    nombre              nvarchar(100) NOT NULL,
    edad                int           NULL,
    ciudad              nvarchar(50)  NOT NULL,
    rango_edad          AS (CASE WHEN edad IS NULL THEN 'DESCONOCIDO' WHEN edad < 30 THEN '18-29' WHEN edad < 45 THEN '30-44' WHEN edad < 60 THEN '45-59' ELSE '60+' END) PERSISTED,
    hash_atributos      AS (CAST(HASHBYTES('SHA2_256', CONCAT(nombre, N'|', edad, N'|', ciudad)) AS binary(32))) PERSISTED,
    fecha_insercion     datetime2(0)  NOT NULL CONSTRAINT DF_Dim_Cliente_fi DEFAULT SYSDATETIME(),
    fecha_actualizacion datetime2(0)  NULL
);
IF OBJECT_ID(N'dw.Dim_Producto', N'U') IS NULL
CREATE TABLE dw.Dim_Producto (
    sk_producto         int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Dim_Producto PRIMARY KEY,
    id_producto         varchar(12)   NOT NULL CONSTRAINT UQ_Dim_Producto_id UNIQUE,
    nombre              nvarchar(100) NOT NULL,
    id_categoria        varchar(12)   NOT NULL,
    nombre_categoria    nvarchar(60)  NOT NULL,
    precio_lista        decimal(12,2) NULL,
    costo_lista         decimal(12,2) NULL,
    hash_atributos      AS (CAST(HASHBYTES('SHA2_256', CONCAT(nombre, N'|', id_categoria, N'|', nombre_categoria, N'|', precio_lista, N'|', costo_lista)) AS binary(32))) PERSISTED,
    fecha_insercion     datetime2(0)  NOT NULL CONSTRAINT DF_Dim_Producto_fi DEFAULT SYSDATETIME(),
    fecha_actualizacion datetime2(0)  NULL
);
IF OBJECT_ID(N'dw.Dim_Sucursal', N'U') IS NULL
CREATE TABLE dw.Dim_Sucursal (
    sk_sucursal         int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Dim_Sucursal PRIMARY KEY,
    id_sucursal         varchar(12)   NOT NULL CONSTRAINT UQ_Dim_Sucursal_id UNIQUE,
    nombre              nvarchar(60)  NOT NULL,
    ciudad              nvarchar(50)  NOT NULL,
    hash_atributos      AS (CAST(HASHBYTES('SHA2_256', CONCAT(nombre, N'|', ciudad)) AS binary(32))) PERSISTED,
    fecha_insercion     datetime2(0)  NOT NULL CONSTRAINT DF_Dim_Sucursal_fi DEFAULT SYSDATETIME(),
    fecha_actualizacion datetime2(0)  NULL
);
IF OBJECT_ID(N'dw.Dim_Fecha', N'U') IS NULL
CREATE TABLE dw.Dim_Fecha (
    sk_fecha         int           NOT NULL CONSTRAINT PK_Dim_Fecha PRIMARY KEY,
    fecha            date          NOT NULL CONSTRAINT UQ_Dim_Fecha_fecha UNIQUE,
    anio             smallint      NOT NULL,
    semestre         tinyint       NOT NULL,
    trimestre        tinyint       NOT NULL,
    mes              tinyint       NOT NULL,
    nombre_mes       nvarchar(12)  NOT NULL,
    nombre_mes_corto nvarchar(3)   NOT NULL,
    etiqueta_mes     nvarchar(10)  NOT NULL,
    anio_mes         char(7)       NOT NULL,
    dia              tinyint       NOT NULL,
    dia_semana       tinyint       NOT NULL,
    nombre_dia       nvarchar(10)  NOT NULL,
    semana_iso       tinyint       NOT NULL,
    es_fin_de_semana bit           NOT NULL,
    CONSTRAINT CK_Dim_Fecha_sk CHECK (sk_fecha = CONVERT(int, CONVERT(char(8), fecha, 112)))
);
GO
PRINT 'Dimensiones listas.';
