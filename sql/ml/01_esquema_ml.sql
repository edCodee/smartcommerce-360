-- SmartCommerce 360 - Resultados de la segmentación K-Means (esquema ml del DW)
-- Cada entrenamiento queda registrado; el vigente se expone en las vistas *_vigente para la API REST.
-- Uso: sqlcmd -S localhost -E -I -i sql/ml/01_esquema_ml.sql -v DB="SC360_DW"
USE [$(DB)];
GO
IF SCHEMA_ID(N'ml') IS NULL EXEC (N'CREATE SCHEMA ml');
GO
IF OBJECT_ID(N'ml.Modelo_Ejecucion', N'U') IS NULL
CREATE TABLE ml.Modelo_Ejecucion (
    id_modelo        int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Modelo_Ejecucion PRIMARY KEY,
    fecha            datetime2(0)  NOT NULL CONSTRAINT DF_Modelo_Ejecucion_fecha DEFAULT SYSDATETIME(),
    algoritmo        varchar(30)   NOT NULL,
    k                int           NOT NULL,
    semilla          int           NOT NULL,
    variables        nvarchar(200) NOT NULL,
    estandarizacion  nvarchar(60)  NOT NULL,
    n_clientes       int           NOT NULL,
    silhouette       decimal(9,6)  NULL,
    inercia          decimal(18,6) NULL,
    vigente          bit           NOT NULL CONSTRAINT DF_Modelo_Ejecucion_vigente DEFAULT 0
);
IF OBJECT_ID(N'ml.Resumen_Cluster', N'U') IS NULL
CREATE TABLE ml.Resumen_Cluster (
    id_modelo            int            NOT NULL CONSTRAINT FK_Resumen_Cluster_Modelo REFERENCES ml.Modelo_Ejecucion (id_modelo),
    cluster              int            NOT NULL,
    segmento             nvarchar(60)   NOT NULL,
    clientes             int            NOT NULL,
    porcentaje_clientes  decimal(9,2)   NOT NULL,
    gasto_promedio       decimal(18,2)  NOT NULL,
    frecuencia_promedio  decimal(9,2)   NOT NULL,
    edad_promedio        decimal(9,2)   NOT NULL,
    ticket_promedio      decimal(18,2)  NOT NULL,
    porcentaje_ingresos  decimal(9,2)   NOT NULL,
    categoria_principal  nvarchar(60)   NULL,
    centro_edad          decimal(18,4)  NOT NULL,
    centro_gasto         decimal(18,4)  NOT NULL,
    centro_frecuencia    decimal(18,4)  NOT NULL,
    centro_z_edad        decimal(18,6)  NOT NULL,
    centro_z_gasto       decimal(18,6)  NOT NULL,
    centro_z_frecuencia  decimal(18,6)  NOT NULL,
    interpretacion       nvarchar(600)  NOT NULL,
    recomendacion        nvarchar(600)  NOT NULL,
    CONSTRAINT PK_Resumen_Cluster PRIMARY KEY (id_modelo, cluster)
);
IF OBJECT_ID(N'ml.Segmentacion_Cliente', N'U') IS NULL
CREATE TABLE ml.Segmentacion_Cliente (
    id_modelo         int            NOT NULL CONSTRAINT FK_Segmentacion_Modelo REFERENCES ml.Modelo_Ejecucion (id_modelo),
    sk_cliente        int            NOT NULL CONSTRAINT FK_Segmentacion_Cliente REFERENCES dw.Dim_Cliente (sk_cliente),
    id_cliente        varchar(12)    NOT NULL,
    cliente           nvarchar(100)  NOT NULL,
    edad              int            NOT NULL,
    ciudad            nvarchar(50)   NOT NULL,
    gasto_total       decimal(18,2)  NOT NULL,
    frecuencia        int            NOT NULL,
    ticket_promedio   decimal(18,2)  NOT NULL,
    cluster           int            NOT NULL,
    segmento          nvarchar(60)   NOT NULL,
    distancia_centro  decimal(18,6)  NOT NULL,
    CONSTRAINT PK_Segmentacion_Cliente PRIMARY KEY (id_modelo, sk_cliente)
);
GO
CREATE OR ALTER VIEW ml.vw_modelo_vigente AS
SELECT TOP (1) id_modelo, fecha, algoritmo, k, semilla, variables, estandarizacion, n_clientes, silhouette, inercia
FROM ml.Modelo_Ejecucion WHERE vigente = 1 ORDER BY id_modelo DESC;
GO
CREATE OR ALTER VIEW ml.vw_clusters_vigentes AS
SELECT r.* FROM ml.Resumen_Cluster r JOIN ml.vw_modelo_vigente m ON m.id_modelo = r.id_modelo;
GO
CREATE OR ALTER VIEW ml.vw_segmentacion_vigente AS
SELECT s.* FROM ml.Segmentacion_Cliente s JOIN ml.vw_modelo_vigente m ON m.id_modelo = s.id_modelo;
GO
PRINT 'Esquema ml listo.';
