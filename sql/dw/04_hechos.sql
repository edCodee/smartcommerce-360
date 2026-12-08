-- SmartCommerce 360 - Tablas de hechos
-- Fact_Ventas: granularidad = una línea individual de venta. Clave de negocio única: sistema_origen + id_detalle_origen.
-- Las medidas derivadas son columnas calculadas persistidas con las fórmulas del enunciado:
--   total bruto = cantidad x precio unitario
--   total neto  = total bruto x (1 - descuento)          (descuento como proporción de 0 a 1)
--   costo total = cantidad x costo unitario
--   margen      = total neto - costo total
-- Fact_Tendencias (producto-fecha) y Fact_Inventario (producto-sucursal) tienen otra granularidad:
-- se relacionan solo mediante dimensiones compartidas y nunca se unen con Fact_Ventas.
-- Uso: sqlcmd -S localhost -E -I -i sql/dw/04_hechos.sql -v DB="SC360_DW"
USE [$(DB)];
GO
IF OBJECT_ID(N'dw.Fact_Ventas', N'U') IS NULL
CREATE TABLE dw.Fact_Ventas (
    sk_venta_linea      bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_Fact_Ventas PRIMARY KEY,
    sk_fecha            int           NOT NULL CONSTRAINT FK_Fact_Ventas_Fecha    REFERENCES dw.Dim_Fecha (sk_fecha),
    sk_cliente          int           NOT NULL CONSTRAINT FK_Fact_Ventas_Cliente  REFERENCES dw.Dim_Cliente (sk_cliente),
    sk_producto         int           NOT NULL CONSTRAINT FK_Fact_Ventas_Producto REFERENCES dw.Dim_Producto (sk_producto),
    sk_sucursal         int           NOT NULL CONSTRAINT FK_Fact_Ventas_Sucursal REFERENCES dw.Dim_Sucursal (sk_sucursal),
    sistema_origen      varchar(10)   NOT NULL CONSTRAINT CK_Fact_Ventas_sistema CHECK (sistema_origen IN ('ODOO', 'SQLSERVER', 'CSV')),
    id_venta_origen     varchar(20)   NOT NULL,
    id_detalle_origen   varchar(20)   NOT NULL,
    cantidad            int           NOT NULL CONSTRAINT CK_Fact_Ventas_cantidad CHECK (cantidad > 0),
    precio_unitario     decimal(12,2) NOT NULL CONSTRAINT CK_Fact_Ventas_precio CHECK (precio_unitario >= 0),
    descuento           decimal(5,4)  NOT NULL CONSTRAINT CK_Fact_Ventas_descuento CHECK (descuento BETWEEN 0 AND 1),
    costo_unitario      decimal(12,2) NOT NULL CONSTRAINT CK_Fact_Ventas_costo CHECK (costo_unitario >= 0),
    total_bruto         AS (CAST(cantidad * precio_unitario AS decimal(18,2))) PERSISTED,
    total_neto          AS (CAST(cantidad * precio_unitario * (1 - descuento) AS decimal(18,4))) PERSISTED,
    costo_total         AS (CAST(cantidad * costo_unitario AS decimal(18,2))) PERSISTED,
    margen_comercial    AS (CAST(cantidad * precio_unitario * (1 - descuento) - cantidad * costo_unitario AS decimal(18,4))) PERSISTED,
    id_ejecucion_carga  int           NULL CONSTRAINT FK_Fact_Ventas_Ejecucion REFERENCES ctl.Ejecucion_ETL (id_ejecucion),
    fecha_insercion     datetime2(0)  NOT NULL CONSTRAINT DF_Fact_Ventas_fi DEFAULT SYSDATETIME(),
    fecha_actualizacion datetime2(0)  NULL,
    CONSTRAINT UQ_Fact_Ventas_origen UNIQUE (sistema_origen, id_detalle_origen)
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Fact_Ventas_fecha')
    CREATE INDEX IX_Fact_Ventas_fecha ON dw.Fact_Ventas (sk_fecha) INCLUDE (cantidad, total_neto, margen_comercial);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Fact_Ventas_cliente')
    CREATE INDEX IX_Fact_Ventas_cliente ON dw.Fact_Ventas (sk_cliente) INCLUDE (sistema_origen, id_venta_origen, total_neto);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Fact_Ventas_producto')
    CREATE INDEX IX_Fact_Ventas_producto ON dw.Fact_Ventas (sk_producto) INCLUDE (cantidad, total_neto);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Fact_Ventas_sucursal')
    CREATE INDEX IX_Fact_Ventas_sucursal ON dw.Fact_Ventas (sk_sucursal) INCLUDE (total_neto, margen_comercial);
GO
IF OBJECT_ID(N'dw.Fact_Tendencias', N'U') IS NULL
CREATE TABLE dw.Fact_Tendencias (
    sk_tendencia        int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Fact_Tendencias PRIMARY KEY,
    id_tendencia        varchar(12)   NOT NULL CONSTRAINT UQ_Fact_Tendencias_id UNIQUE,
    sk_producto         int           NOT NULL CONSTRAINT FK_Fact_Tendencias_Producto REFERENCES dw.Dim_Producto (sk_producto),
    sk_fecha            int           NOT NULL CONSTRAINT FK_Fact_Tendencias_Fecha    REFERENCES dw.Dim_Fecha (sk_fecha),
    factor_tendencia    decimal(6,4)  NOT NULL CONSTRAINT CK_Fact_Tendencias_factor CHECK (factor_tendencia BETWEEN -1 AND 1),
    justificacion       nvarchar(200) NOT NULL,
    id_ejecucion_carga  int           NULL CONSTRAINT FK_Fact_Tendencias_Ejecucion REFERENCES ctl.Ejecucion_ETL (id_ejecucion),
    fecha_insercion     datetime2(0)  NOT NULL CONSTRAINT DF_Fact_Tendencias_fi DEFAULT SYSDATETIME(),
    fecha_actualizacion datetime2(0)  NULL
);
IF OBJECT_ID(N'dw.Fact_Inventario', N'U') IS NULL
CREATE TABLE dw.Fact_Inventario (
    sk_producto         int           NOT NULL CONSTRAINT FK_Fact_Inventario_Producto REFERENCES dw.Dim_Producto (sk_producto),
    sk_sucursal         int           NOT NULL CONSTRAINT FK_Fact_Inventario_Sucursal REFERENCES dw.Dim_Sucursal (sk_sucursal),
    stock               int           NOT NULL CONSTRAINT CK_Fact_Inventario_stock CHECK (stock >= 0),
    id_ejecucion_carga  int           NULL CONSTRAINT FK_Fact_Inventario_Ejecucion REFERENCES ctl.Ejecucion_ETL (id_ejecucion),
    fecha_insercion     datetime2(0)  NOT NULL CONSTRAINT DF_Fact_Inventario_fi DEFAULT SYSDATETIME(),
    fecha_actualizacion datetime2(0)  NULL,
    CONSTRAINT PK_Fact_Inventario PRIMARY KEY (sk_producto, sk_sucursal)
);
GO
PRINT 'Tablas de hechos listas.';
