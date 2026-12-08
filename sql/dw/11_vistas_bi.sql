-- SmartCommerce 360 - Vistas de consumo para Power BI (esquema bi)
-- Nombres legibles, solo las columnas necesarias y sin miembros desconocidos (-1).
-- Las claves sk_* conservan el mismo nombre en dimensiones y hechos para que Power BI detecte las relaciones.
-- Uso: sqlcmd -S localhost -E -I -i sql/dw/11_vistas_bi.sql -v DB="SC360_DW"
USE [$(DB)];
GO
IF SCHEMA_ID(N'bi') IS NULL EXEC (N'CREATE SCHEMA bi');
GO
CREATE OR ALTER VIEW bi.Fecha AS
SELECT sk_fecha, fecha AS Fecha, anio AS [Año], semestre AS Semestre, CONCAT('T', trimestre) AS Trimestre,
       mes AS MesNumero, nombre_mes AS Mes, nombre_mes_corto AS MesCorto, anio_mes AS [AñoMes], etiqueta_mes AS EtiquetaMes,
       dia AS Dia, dia_semana AS DiaSemanaNumero, nombre_dia AS DiaSemana, semana_iso AS SemanaISO, es_fin_de_semana AS EsFinDeSemana
FROM dw.Dim_Fecha;
GO
CREATE OR ALTER VIEW bi.Cliente AS
SELECT sk_cliente, id_cliente AS IdCliente, nombre AS Cliente, edad AS Edad, rango_edad AS RangoEdad, ciudad AS Ciudad
FROM dw.Dim_Cliente WHERE sk_cliente > 0;
GO
CREATE OR ALTER VIEW bi.Producto AS
SELECT sk_producto, id_producto AS IdProducto, nombre AS Producto, id_categoria AS IdCategoria, nombre_categoria AS Categoria,
       precio_lista AS PrecioLista, costo_lista AS CostoLista
FROM dw.Dim_Producto WHERE sk_producto > 0;
GO
CREATE OR ALTER VIEW bi.Sucursal AS
SELECT sk_sucursal, id_sucursal AS IdSucursal, nombre AS Sucursal, ciudad AS Ciudad
FROM dw.Dim_Sucursal WHERE sk_sucursal > 0;
GO
CREATE OR ALTER VIEW bi.Ventas AS
SELECT sk_venta_linea, sk_fecha, sk_cliente, sk_producto, sk_sucursal,
       sistema_origen AS SistemaOrigen,
       CONCAT(sistema_origen, '-', id_venta_origen) AS IdVenta,
       id_detalle_origen AS IdDetalle,
       cantidad AS Cantidad, precio_unitario AS PrecioUnitario, descuento AS Descuento, costo_unitario AS CostoUnitario,
       total_bruto AS TotalBruto, total_neto AS TotalNeto, costo_total AS CostoTotal, margen_comercial AS MargenComercial
FROM dw.Fact_Ventas;
GO
CREATE OR ALTER VIEW bi.Tendencias AS
SELECT sk_tendencia, id_tendencia AS IdTendencia, sk_producto, sk_fecha, factor_tendencia AS FactorTendencia, justificacion AS Justificacion
FROM dw.Fact_Tendencias;
GO
CREATE OR ALTER VIEW bi.Inventario AS
SELECT sk_producto, sk_sucursal, stock AS Stock
FROM dw.Fact_Inventario;
GO
PRINT 'Vistas bi listas.';
