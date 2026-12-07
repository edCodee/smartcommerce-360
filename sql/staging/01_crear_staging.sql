-- SmartCommerce 360 - Staging Area (salida de KNIME, entrada de SSIS)
-- Uso: sqlcmd -S localhost -E -i sql/staging/01_crear_staging.sql -v DB="SC360_Staging"
-- Idempotente: crea solo lo que no existe. KNIME reemplaza el contenido en cada ejecución.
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
IF SCHEMA_ID(N'stg') IS NULL EXEC (N'CREATE SCHEMA stg');
GO

-- Odoo (extraído por la API con paginación)
IF OBJECT_ID(N'stg.odoo_clientes', N'U') IS NULL
CREATE TABLE stg.odoo_clientes (
    id_cliente       varchar(12)   NOT NULL CONSTRAINT PK_stg_odoo_clientes PRIMARY KEY,
    nombre           nvarchar(100) NOT NULL,
    edad             int           NOT NULL,
    ciudad           nvarchar(50)  NOT NULL,
    fecha_extraccion datetime2(0)  NOT NULL CONSTRAINT DF_stg_odoo_clientes_fe DEFAULT SYSDATETIME()
);
IF OBJECT_ID(N'stg.odoo_categorias', N'U') IS NULL
CREATE TABLE stg.odoo_categorias (
    id_categoria     varchar(12)   NOT NULL CONSTRAINT PK_stg_odoo_categorias PRIMARY KEY,
    nombre           nvarchar(60)  NOT NULL,
    fecha_extraccion datetime2(0)  NOT NULL CONSTRAINT DF_stg_odoo_categorias_fe DEFAULT SYSDATETIME()
);
IF OBJECT_ID(N'stg.odoo_productos', N'U') IS NULL
CREATE TABLE stg.odoo_productos (
    id_producto      varchar(12)   NOT NULL CONSTRAINT PK_stg_odoo_productos PRIMARY KEY,
    nombre           nvarchar(100) NOT NULL,
    id_categoria     varchar(12)   NOT NULL,
    precio           decimal(12,2) NOT NULL,
    costo            decimal(12,2) NOT NULL,
    fecha_extraccion datetime2(0)  NOT NULL CONSTRAINT DF_stg_odoo_productos_fe DEFAULT SYSDATETIME()
);
IF OBJECT_ID(N'stg.odoo_sucursales', N'U') IS NULL
CREATE TABLE stg.odoo_sucursales (
    id_sucursal      varchar(12)   NOT NULL CONSTRAINT PK_stg_odoo_sucursales PRIMARY KEY,
    nombre           nvarchar(60)  NOT NULL,
    ciudad           nvarchar(50)  NOT NULL,
    fecha_extraccion datetime2(0)  NOT NULL CONSTRAINT DF_stg_odoo_sucursales_fe DEFAULT SYSDATETIME()
);
IF OBJECT_ID(N'stg.odoo_inventario', N'U') IS NULL
CREATE TABLE stg.odoo_inventario (
    id_producto      varchar(12)   NOT NULL,
    id_sucursal      varchar(12)   NOT NULL,
    stock            int           NOT NULL,
    fecha_extraccion datetime2(0)  NOT NULL CONSTRAINT DF_stg_odoo_inventario_fe DEFAULT SYSDATETIME(),
    CONSTRAINT PK_stg_odoo_inventario PRIMARY KEY (id_producto, id_sucursal)
);
IF OBJECT_ID(N'stg.odoo_ventas', N'U') IS NULL
CREATE TABLE stg.odoo_ventas (
    id_venta         varchar(20)   NOT NULL CONSTRAINT PK_stg_odoo_ventas PRIMARY KEY,
    id_cliente       varchar(12)   NOT NULL,
    id_sucursal      varchar(12)   NOT NULL,
    fecha            date          NOT NULL,
    fecha_extraccion datetime2(0)  NOT NULL CONSTRAINT DF_stg_odoo_ventas_fe DEFAULT SYSDATETIME()
);
IF OBJECT_ID(N'stg.odoo_detalles', N'U') IS NULL
CREATE TABLE stg.odoo_detalles (
    id_detalle       varchar(20)   NOT NULL CONSTRAINT PK_stg_odoo_detalles PRIMARY KEY,
    id_venta         varchar(20)   NOT NULL,
    id_producto      varchar(12)   NOT NULL,
    cantidad         int           NOT NULL,
    precio_unitario  decimal(12,2) NOT NULL,
    descuento        decimal(5,4)  NOT NULL,
    costo_unitario   decimal(12,2) NOT NULL,
    fecha_extraccion datetime2(0)  NOT NULL CONSTRAINT DF_stg_odoo_detalles_fe DEFAULT SYSDATETIME()
);

-- CSV procesados por KNIME (solo registros válidos, incluidos los corregidos)
IF OBJECT_ID(N'stg.csv_ventas_historicas', N'U') IS NULL
CREATE TABLE stg.csv_ventas_historicas (
    id_detalle         varchar(20)   NOT NULL CONSTRAINT PK_stg_csv_ventas_historicas PRIMARY KEY,
    id_venta           varchar(20)   NOT NULL,
    id_cliente         varchar(12)   NOT NULL,
    id_producto        varchar(12)   NOT NULL,
    id_sucursal        varchar(12)   NOT NULL,
    fecha              date          NOT NULL,
    cantidad           int           NOT NULL CONSTRAINT CK_stg_csv_hist_cantidad CHECK (cantidad > 0),
    precio_unitario    decimal(12,2) NOT NULL,
    descuento          decimal(5,4)  NOT NULL CONSTRAINT CK_stg_csv_hist_descuento CHECK (descuento BETWEEN 0 AND 1),
    costo_unitario     decimal(12,2) NOT NULL,
    registro_corregido bit           NOT NULL CONSTRAINT DF_stg_csv_hist_corr DEFAULT 0,
    fecha_extraccion   datetime2(0)  NOT NULL CONSTRAINT DF_stg_csv_hist_fe DEFAULT SYSDATETIME()
);
IF OBJECT_ID(N'stg.csv_tendencias', N'U') IS NULL
CREATE TABLE stg.csv_tendencias (
    id_tendencia       varchar(12)   NOT NULL CONSTRAINT PK_stg_csv_tendencias PRIMARY KEY,
    id_producto        varchar(12)   NOT NULL,
    fecha              date          NOT NULL,
    factor_tendencia   decimal(6,4)  NOT NULL CONSTRAINT CK_stg_csv_tend_factor CHECK (factor_tendencia BETWEEN -1 AND 1),
    justificacion      nvarchar(200) NOT NULL,
    registro_corregido bit           NOT NULL CONSTRAINT DF_stg_csv_tend_corr DEFAULT 0,
    fecha_extraccion   datetime2(0)  NOT NULL CONSTRAINT DF_stg_csv_tend_fe DEFAULT SYSDATETIME()
);

-- Registros que no pueden corregirse, con el motivo de exclusión
IF OBJECT_ID(N'stg.rechazos', N'U') IS NULL
CREATE TABLE stg.rechazos (
    id_rechazo       int IDENTITY(1,1) NOT NULL CONSTRAINT PK_stg_rechazos PRIMARY KEY,
    fuente           varchar(40)    NOT NULL,
    clave_negocio    varchar(40)    NULL,
    motivo           nvarchar(200)  NOT NULL,
    datos_originales nvarchar(1000) NULL,
    fecha_extraccion datetime2(0)   NOT NULL CONSTRAINT DF_stg_rechazos_fe DEFAULT SYSDATETIME()
);

-- Conteos de calidad por ejecución y fuente (histórico, no se borra)
IF OBJECT_ID(N'stg.control_calidad', N'U') IS NULL
CREATE TABLE stg.control_calidad (
    id_control     int IDENTITY(1,1) NOT NULL CONSTRAINT PK_stg_control_calidad PRIMARY KEY,
    id_ejecucion   varchar(40)  NOT NULL,
    fuente         varchar(40)  NOT NULL,
    extraidos      int          NOT NULL,
    duplicados     int          NOT NULL,
    corregidos     int          NOT NULL,
    rechazados     int          NOT NULL,
    validos        int          NOT NULL,
    cargados       int          NOT NULL,
    fecha_registro datetime2(0) NOT NULL CONSTRAINT DF_stg_control_calidad_fr DEFAULT SYSDATETIME()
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
UNION ALL SELECT 'rechazos', COUNT(*) FROM stg.rechazos;
GO
PRINT 'Staging $(DB) lista.';
