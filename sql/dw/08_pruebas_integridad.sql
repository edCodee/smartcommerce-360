-- SmartCommerce 360 - Pruebas de integridad y de las fórmulas del DW
-- Todo se ejecuta dentro de una transacción que se revierte: no deja datos.
-- Devuelve: prueba | esperado | obtenido | detalle
-- Uso: sqlcmd -S localhost -E -I -d SC360_DW -i sql/dw/08_pruebas_integridad.sql
SET NOCOUNT ON;
SET XACT_ABORT OFF;
DECLARE @r TABLE (n int IDENTITY(1,1), prueba nvarchar(200), esperado nvarchar(60), obtenido nvarchar(60), detalle nvarchar(200));
DECLARE @c int, @p int, @s int, @f int;

BEGIN TRANSACTION;
SELECT @f = MIN(sk_fecha) FROM dw.Dim_Fecha;
INSERT INTO dw.Dim_Cliente (id_cliente, nombre, edad, ciudad) VALUES ('ZZ_PRUEBA', N'Cliente de prueba', 35, N'AMBATO');
SET @c = SCOPE_IDENTITY();
INSERT INTO dw.Dim_Producto (id_producto, nombre, id_categoria, nombre_categoria, precio_lista, costo_lista) VALUES ('ZZ_PRUEBA', N'Producto de prueba', 'CAT_ZZ', N'Prueba', 100.00, 65.00);
SET @p = SCOPE_IDENTITY();
INSERT INTO dw.Dim_Sucursal (id_sucursal, nombre, ciudad) VALUES ('ZZ_PRUEBA', N'Sucursal de prueba', N'AMBATO');
SET @s = SCOPE_IDENTITY();

-- Fórmulas: 2 unidades x 100.00 con 15 % de descuento y costo 65.00
INSERT INTO dw.Fact_Ventas (sk_fecha, sk_cliente, sk_producto, sk_sucursal, sistema_origen, id_venta_origen, id_detalle_origen, cantidad, precio_unitario, descuento, costo_unitario)
VALUES (@f, @c, @p, @s, 'CSV', 'ZZ_V1', 'ZZ_D1', 2, 100.00, 0.15, 65.00);
INSERT INTO @r (prueba, esperado, obtenido, detalle)
SELECT N'Total bruto = cantidad x precio (2 x 100.00)', '200.00', CONVERT(varchar(30), total_bruto), N'' FROM dw.Fact_Ventas WHERE sistema_origen = 'CSV' AND id_detalle_origen = 'ZZ_D1'
UNION ALL SELECT N'Total neto = bruto x (1 - descuento) (200.00 x 0.85)', '170.0000', CONVERT(varchar(30), total_neto), N'' FROM dw.Fact_Ventas WHERE sistema_origen = 'CSV' AND id_detalle_origen = 'ZZ_D1'
UNION ALL SELECT N'Costo total = cantidad x costo (2 x 65.00)', '130.00', CONVERT(varchar(30), costo_total), N'' FROM dw.Fact_Ventas WHERE sistema_origen = 'CSV' AND id_detalle_origen = 'ZZ_D1'
UNION ALL SELECT N'Margen = total neto - costo total (170 - 130)', '40.0000', CONVERT(varchar(30), margen_comercial), N'' FROM dw.Fact_Ventas WHERE sistema_origen = 'CSV' AND id_detalle_origen = 'ZZ_D1';

BEGIN TRY
    INSERT INTO dw.Fact_Ventas (sk_fecha, sk_cliente, sk_producto, sk_sucursal, sistema_origen, id_venta_origen, id_detalle_origen, cantidad, precio_unitario, descuento, costo_unitario)
    VALUES (@f, @c, @p, @s, 'ODOO', 'ZZ_V1', 'ZZ_D1', 1, 10.00, 0, 5.00);
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Mismo id_detalle desde otro sistema de origen', 'aceptado', 'aceptado', N'');
END TRY BEGIN CATCH
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Mismo id_detalle desde otro sistema de origen', 'aceptado', 'rechazado', CONCAT(N'Error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
    INSERT INTO dw.Fact_Ventas (sk_fecha, sk_cliente, sk_producto, sk_sucursal, sistema_origen, id_venta_origen, id_detalle_origen, cantidad, precio_unitario, descuento, costo_unitario)
    VALUES (@f, @c, @p, @s, 'CSV', 'ZZ_V1', 'ZZ_D1', 1, 10.00, 0, 5.00);
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Línea duplicada (mismo sistema e id_detalle)', 'rechazado', 'aceptado', N'');
END TRY BEGIN CATCH
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Línea duplicada (mismo sistema e id_detalle)', 'rechazado', 'rechazado', CONCAT(N'Error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
    INSERT INTO dw.Fact_Ventas (sk_fecha, sk_cliente, sk_producto, sk_sucursal, sistema_origen, id_venta_origen, id_detalle_origen, cantidad, precio_unitario, descuento, costo_unitario)
    VALUES (@f, @c, @p, @s, 'CSV', 'ZZ_V2', 'ZZ_D2', 1, 10.00, 1.50, 5.00);
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Descuento fuera de 0 a 1 (1.50)', 'rechazado', 'aceptado', N'');
END TRY BEGIN CATCH
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Descuento fuera de 0 a 1 (1.50)', 'rechazado', 'rechazado', CONCAT(N'Error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
    INSERT INTO dw.Fact_Ventas (sk_fecha, sk_cliente, sk_producto, sk_sucursal, sistema_origen, id_venta_origen, id_detalle_origen, cantidad, precio_unitario, descuento, costo_unitario)
    VALUES (@f, @c, @p, @s, 'CSV', 'ZZ_V3', 'ZZ_D3', 0, 10.00, 0, 5.00);
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Cantidad no positiva (0)', 'rechazado', 'aceptado', N'');
END TRY BEGIN CATCH
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Cantidad no positiva (0)', 'rechazado', 'rechazado', CONCAT(N'Error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
    INSERT INTO dw.Fact_Ventas (sk_fecha, sk_cliente, sk_producto, sk_sucursal, sistema_origen, id_venta_origen, id_detalle_origen, cantidad, precio_unitario, descuento, costo_unitario)
    VALUES (@f, @c, @p, @s, 'OTRO', 'ZZ_V4', 'ZZ_D4', 1, 10.00, 0, 5.00);
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Sistema de origen no permitido (OTRO)', 'rechazado', 'aceptado', N'');
END TRY BEGIN CATCH
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Sistema de origen no permitido (OTRO)', 'rechazado', 'rechazado', CONCAT(N'Error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
    INSERT INTO dw.Fact_Ventas (sk_fecha, sk_cliente, sk_producto, sk_sucursal, sistema_origen, id_venta_origen, id_detalle_origen, cantidad, precio_unitario, descuento, costo_unitario)
    VALUES (@f, 999999, @p, @s, 'CSV', 'ZZ_V5', 'ZZ_D5', 1, 10.00, 0, 5.00);
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Cliente inexistente (clave foránea)', 'rechazado', 'aceptado', N'');
END TRY BEGIN CATCH
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Cliente inexistente (clave foránea)', 'rechazado', 'rechazado', CONCAT(N'Error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
    INSERT INTO dw.Fact_Ventas (sk_fecha, sk_cliente, sk_producto, sk_sucursal, sistema_origen, id_venta_origen, id_detalle_origen, cantidad, precio_unitario, descuento, costo_unitario)
    VALUES (18000101, @c, @p, @s, 'CSV', 'ZZ_V6', 'ZZ_D6', 1, 10.00, 0, 5.00);
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Fecha inexistente en Dim_Fecha (clave foránea)', 'rechazado', 'aceptado', N'');
END TRY BEGIN CATCH
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Fecha inexistente en Dim_Fecha (clave foránea)', 'rechazado', 'rechazado', CONCAT(N'Error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
    INSERT INTO dw.Dim_Cliente (id_cliente, nombre, edad, ciudad) VALUES ('ZZ_PRUEBA', N'Duplicado', 40, N'QUITO');
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Clave de negocio duplicada en Dim_Cliente', 'rechazado', 'aceptado', N'');
END TRY BEGIN CATCH
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Clave de negocio duplicada en Dim_Cliente', 'rechazado', 'rechazado', CONCAT(N'Error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
    INSERT INTO dw.Fact_Tendencias (id_tendencia, sk_producto, sk_fecha, factor_tendencia, justificacion) VALUES ('ZZ_T1', @p, @f, 1.50, N'Prueba');
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Factor de tendencia fuera de -1 a 1 (1.50)', 'rechazado', 'aceptado', N'');
END TRY BEGIN CATCH
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Factor de tendencia fuera de -1 a 1 (1.50)', 'rechazado', 'rechazado', CONCAT(N'Error ', ERROR_NUMBER()));
END CATCH;

INSERT INTO dw.Fact_Inventario (sk_producto, sk_sucursal, stock) VALUES (@p, @s, 10);
BEGIN TRY
    INSERT INTO dw.Fact_Inventario (sk_producto, sk_sucursal, stock) VALUES (@p, @s, 20);
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Inventario duplicado por producto y sucursal', 'rechazado', 'aceptado', N'');
END TRY BEGIN CATCH
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Inventario duplicado por producto y sucursal', 'rechazado', 'rechazado', CONCAT(N'Error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
    INSERT INTO dw.Dim_Fecha (sk_fecha, fecha, anio, semestre, trimestre, mes, nombre_mes, nombre_mes_corto, etiqueta_mes, anio_mes, dia, dia_semana, nombre_dia, semana_iso, es_fin_de_semana)
    VALUES (20991231, '2099-12-30', 2099, 2, 4, 12, N'Diciembre', N'Dic', N'Dic 2099', '2099-12', 30, 3, N'Miércoles', 1, 0);
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Clave de Dim_Fecha incoherente con la fecha', 'rechazado', 'aceptado', N'');
END TRY BEGIN CATCH
    INSERT INTO @r (prueba, esperado, obtenido, detalle) VALUES (N'Clave de Dim_Fecha incoherente con la fecha', 'rechazado', 'rechazado', CONCAT(N'Error ', ERROR_NUMBER()));
END CATCH;

ROLLBACK TRANSACTION;

-- Sin residuos y contadores IDENTITY restaurados
INSERT INTO @r (prueba, esperado, obtenido, detalle)
SELECT N'Sin datos de prueba después del ROLLBACK', '0',
       CONVERT(varchar(10), (SELECT COUNT(*) FROM dw.Dim_Cliente WHERE id_cliente = 'ZZ_PRUEBA') + (SELECT COUNT(*) FROM dw.Fact_Ventas WHERE id_detalle_origen LIKE 'ZZ[_]%')), N'';
DECLARE @m bigint;
SELECT @m = ISNULL(MAX(sk_cliente), 0) FROM dw.Dim_Cliente WHERE sk_cliente > 0;   DBCC CHECKIDENT ('dw.Dim_Cliente', RESEED, @m) WITH NO_INFOMSGS;
SELECT @m = ISNULL(MAX(sk_producto), 0) FROM dw.Dim_Producto WHERE sk_producto > 0; DBCC CHECKIDENT ('dw.Dim_Producto', RESEED, @m) WITH NO_INFOMSGS;
SELECT @m = ISNULL(MAX(sk_sucursal), 0) FROM dw.Dim_Sucursal WHERE sk_sucursal > 0; DBCC CHECKIDENT ('dw.Dim_Sucursal', RESEED, @m) WITH NO_INFOMSGS;
SELECT @m = ISNULL(MAX(sk_venta_linea), 0) FROM dw.Fact_Ventas;                      DBCC CHECKIDENT ('dw.Fact_Ventas', RESEED, @m) WITH NO_INFOMSGS;
SELECT @m = ISNULL(MAX(sk_tendencia), 0) FROM dw.Fact_Tendencias;                    DBCC CHECKIDENT ('dw.Fact_Tendencias', RESEED, @m) WITH NO_INFOMSGS;

SELECT CONCAT(prueba, '|', esperado, '|', obtenido, '|', detalle) FROM @r ORDER BY n;
