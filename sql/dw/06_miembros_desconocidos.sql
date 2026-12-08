-- SmartCommerce 360 - Miembros desconocidos (clave sustituta -1)
-- Permiten mantener las claves foráneas aun si llegara una referencia no resuelta; el ETL valida que ningún hecho los use.
-- Dim_Fecha no lleva miembro desconocido para conservar un calendario continuo (requisito de tabla de fechas en Power BI).
-- Uso: sqlcmd -S localhost -E -I -i sql/dw/06_miembros_desconocidos.sql -v DB="SC360_DW"
USE [$(DB)];
GO
SET IDENTITY_INSERT dw.Dim_Cliente ON;
IF NOT EXISTS (SELECT 1 FROM dw.Dim_Cliente WHERE sk_cliente = -1)
    INSERT INTO dw.Dim_Cliente (sk_cliente, id_cliente, nombre, edad, ciudad) VALUES (-1, 'N/D', N'DESCONOCIDO', NULL, N'DESCONOCIDO');
SET IDENTITY_INSERT dw.Dim_Cliente OFF;

SET IDENTITY_INSERT dw.Dim_Producto ON;
IF NOT EXISTS (SELECT 1 FROM dw.Dim_Producto WHERE sk_producto = -1)
    INSERT INTO dw.Dim_Producto (sk_producto, id_producto, nombre, id_categoria, nombre_categoria, precio_lista, costo_lista) VALUES (-1, 'N/D', N'DESCONOCIDO', 'N/D', N'DESCONOCIDO', NULL, NULL);
SET IDENTITY_INSERT dw.Dim_Producto OFF;

SET IDENTITY_INSERT dw.Dim_Sucursal ON;
IF NOT EXISTS (SELECT 1 FROM dw.Dim_Sucursal WHERE sk_sucursal = -1)
    INSERT INTO dw.Dim_Sucursal (sk_sucursal, id_sucursal, nombre, ciudad) VALUES (-1, 'N/D', N'DESCONOCIDO', N'DESCONOCIDO');
SET IDENTITY_INSERT dw.Dim_Sucursal OFF;
GO
PRINT 'Miembros desconocidos listos.';
