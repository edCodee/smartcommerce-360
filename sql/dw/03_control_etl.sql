-- SmartCommerce 360 - Control y trazabilidad del ETL (lo utiliza SSIS en la Fase 5)
-- Uso: sqlcmd -S localhost -E -I -i sql/dw/03_control_etl.sql -v DB="SC360_DW"
USE [$(DB)];
GO
IF OBJECT_ID(N'ctl.Ejecucion_ETL', N'U') IS NULL
CREATE TABLE ctl.Ejecucion_ETL (
    id_ejecucion int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Ejecucion_ETL PRIMARY KEY,
    proceso      varchar(60)    NOT NULL,
    tipo_carga   varchar(12)    NOT NULL CONSTRAINT CK_Ejecucion_ETL_tipo CHECK (tipo_carga IN ('INICIAL', 'INCREMENTAL')),
    inicio       datetime2(0)   NOT NULL CONSTRAINT DF_Ejecucion_ETL_inicio DEFAULT SYSDATETIME(),
    fin          datetime2(0)   NULL,
    estado       varchar(12)    NOT NULL CONSTRAINT DF_Ejecucion_ETL_estado DEFAULT 'EN CURSO'
                                CONSTRAINT CK_Ejecucion_ETL_estado CHECK (estado IN ('EN CURSO', 'EXITOSA', 'FALLIDA')),
    mensaje      nvarchar(2000) NULL
);
IF OBJECT_ID(N'ctl.Control_Carga', N'U') IS NULL
CREATE TABLE ctl.Control_Carga (
    id_control     int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Control_Carga PRIMARY KEY,
    id_ejecucion   int          NOT NULL CONSTRAINT FK_Control_Carga_Ejecucion REFERENCES ctl.Ejecucion_ETL (id_ejecucion),
    fuente         varchar(40)  NOT NULL,
    destino        varchar(60)  NOT NULL,
    extraidos      int          NOT NULL CONSTRAINT DF_Control_Carga_ext DEFAULT 0,
    duplicados     int          NOT NULL CONSTRAINT DF_Control_Carga_dup DEFAULT 0,
    corregidos     int          NOT NULL CONSTRAINT DF_Control_Carga_cor DEFAULT 0,
    rechazados     int          NOT NULL CONSTRAINT DF_Control_Carga_rec DEFAULT 0,
    validos        int          NOT NULL CONSTRAINT DF_Control_Carga_val DEFAULT 0,
    insertados     int          NOT NULL CONSTRAINT DF_Control_Carga_ins DEFAULT 0,
    actualizados   int          NOT NULL CONSTRAINT DF_Control_Carga_act DEFAULT 0,
    sin_cambios    int          NOT NULL CONSTRAINT DF_Control_Carga_sin DEFAULT 0,
    cargados       AS (insertados + actualizados) PERSISTED,
    fecha_registro datetime2(0) NOT NULL CONSTRAINT DF_Control_Carga_fr DEFAULT SYSDATETIME()
);
IF OBJECT_ID(N'ctl.Rechazos_DW', N'U') IS NULL
CREATE TABLE ctl.Rechazos_DW (
    id_rechazo     int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Rechazos_DW PRIMARY KEY,
    id_ejecucion   int           NOT NULL CONSTRAINT FK_Rechazos_DW_Ejecucion REFERENCES ctl.Ejecucion_ETL (id_ejecucion),
    fuente         varchar(40)   NOT NULL,
    destino        varchar(60)   NOT NULL,
    clave_negocio  varchar(60)   NULL,
    motivo         nvarchar(200) NOT NULL,
    fecha_registro datetime2(0)  NOT NULL CONSTRAINT DF_Rechazos_DW_fr DEFAULT SYSDATETIME()
);
IF OBJECT_ID(N'ctl.Marca_Agua', N'U') IS NULL
CREATE TABLE ctl.Marca_Agua (
    fuente      varchar(40)  NOT NULL CONSTRAINT PK_Marca_Agua PRIMARY KEY,
    columna     varchar(60)  NOT NULL,
    valor       varchar(60)  NULL,
    actualizado datetime2(0) NOT NULL CONSTRAINT DF_Marca_Agua_act DEFAULT SYSDATETIME()
);
GO
PRINT 'Tablas de control listas.';
