-- SmartCommerce 360 - Verificación de la carga del DW contra las fuentes (independiente del ETL)
-- Devuelve: prueba | esperado | obtenido
-- Uso: sqlcmd -S localhost -E -I -i sql/dw/10_verificar_carga.sql -v DB="SC360_DW" STG="SC360_Staging" OP="SC360_Operacional"
USE [$(DB)];
SET NOCOUNT ON;
DECLARE @r TABLE (n int IDENTITY(1,1), prueba nvarchar(200), esperado nvarchar(60), obtenido nvarchar(60));
DECLARE @odoo int = (SELECT COUNT(*) FROM [$(STG)].stg.odoo_detalles),
        @sql  int = (SELECT COUNT(*) FROM [$(OP)].dbo.detalle_ventas),
        @csv  int = (SELECT COUNT(*) FROM [$(STG)].stg.csv_ventas_historicas);
DECLARE @ult int = (SELECT MAX(id_ejecucion) FROM ctl.Ejecucion_ETL);

INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Fact_Ventas ODOO = detalles de Odoo en staging', @odoo, COUNT(*) FROM dw.Fact_Ventas WHERE sistema_origen = 'ODOO';
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Fact_Ventas SQLSERVER = detalles de la fuente operacional', @sql, COUNT(*) FROM dw.Fact_Ventas WHERE sistema_origen = 'SQLSERVER';
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Fact_Ventas CSV = histórico procesado por KNIME', @csv, COUNT(*) FROM dw.Fact_Ventas WHERE sistema_origen = 'CSV';
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Fact_Ventas total de líneas', @odoo + @sql + @csv, COUNT(*) FROM dw.Fact_Ventas;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Sin duplicados por sistema_origen + id_detalle_origen', '0', COUNT(*) FROM (SELECT sistema_origen, id_detalle_origen FROM dw.Fact_Ventas GROUP BY sistema_origen, id_detalle_origen HAVING COUNT(*) > 1) x;
INSERT INTO @r (prueba, esperado, obtenido)
SELECT N'Ventas distintas (sistema + id_venta)',
       (SELECT COUNT(*) FROM (SELECT DISTINCT 'ODOO' AS s, id_venta FROM [$(STG)].stg.odoo_detalles
                              UNION ALL SELECT DISTINCT 'SQLSERVER', id_venta FROM [$(OP)].dbo.detalle_ventas
                              UNION ALL SELECT DISTINCT 'CSV', id_venta FROM [$(STG)].stg.csv_ventas_historicas) x),
       (SELECT COUNT(*) FROM (SELECT DISTINCT sistema_origen, id_venta_origen FROM dw.Fact_Ventas) y);
INSERT INTO @r (prueba, esperado, obtenido)
SELECT N'Clientes con compras',
       (SELECT COUNT(DISTINCT id_cliente) FROM (SELECT id_cliente FROM [$(STG)].stg.odoo_ventas UNION ALL SELECT id_cliente FROM [$(OP)].dbo.ventas UNION ALL SELECT id_cliente FROM [$(STG)].stg.csv_ventas_historicas) x),
       (SELECT COUNT(DISTINCT sk_cliente) FROM dw.Fact_Ventas);
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Dim_Cliente = clientes de Odoo', (SELECT COUNT(*) FROM [$(STG)].stg.odoo_clientes), COUNT(*) FROM dw.Dim_Cliente WHERE sk_cliente > 0;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Dim_Producto = productos de Odoo', (SELECT COUNT(*) FROM [$(STG)].stg.odoo_productos), COUNT(*) FROM dw.Dim_Producto WHERE sk_producto > 0;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Dim_Sucursal = sucursales de Odoo', (SELECT COUNT(*) FROM [$(STG)].stg.odoo_sucursales), COUNT(*) FROM dw.Dim_Sucursal WHERE sk_sucursal > 0;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Fact_Tendencias = tendencias procesadas', (SELECT COUNT(*) FROM [$(STG)].stg.csv_tendencias), COUNT(*) FROM dw.Fact_Tendencias;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Fact_Inventario = inventario de Odoo', (SELECT COUNT(*) FROM [$(STG)].stg.odoo_inventario), COUNT(*) FROM dw.Fact_Inventario;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Hechos con miembro desconocido', '0', COUNT(*) FROM dw.Fact_Ventas WHERE sk_cliente = -1 OR sk_producto = -1 OR sk_sucursal = -1;
INSERT INTO @r (prueba, esperado, obtenido)
SELECT N'Ingresos netos del DW = recalculados desde las fuentes',
       CONVERT(varchar(30), (SELECT CAST(SUM(cantidad * precio_unitario * (1 - descuento)) AS decimal(18,2)) FROM
           (SELECT cantidad, precio_unitario, CAST(descuento AS decimal(5,4)) AS descuento FROM [$(STG)].stg.odoo_detalles
            UNION ALL SELECT cantidad, precio_unitario, CAST(descuento AS decimal(5,4)) FROM [$(OP)].dbo.detalle_ventas
            UNION ALL SELECT cantidad, precio_unitario, descuento FROM [$(STG)].stg.csv_ventas_historicas) x)),
       CONVERT(varchar(30), (SELECT CAST(SUM(total_neto) AS decimal(18,2)) FROM dw.Fact_Ventas));
INSERT INTO @r (prueba, esperado, obtenido)
SELECT N'Margen comercial del DW = recalculado desde las fuentes',
       CONVERT(varchar(30), (SELECT CAST(SUM(cantidad * precio_unitario * (1 - descuento) - cantidad * costo_unitario) AS decimal(18,2)) FROM
           (SELECT cantidad, precio_unitario, CAST(descuento AS decimal(5,4)) AS descuento, costo_unitario FROM [$(STG)].stg.odoo_detalles
            UNION ALL SELECT cantidad, precio_unitario, CAST(descuento AS decimal(5,4)), costo_unitario FROM [$(OP)].dbo.detalle_ventas
            UNION ALL SELECT cantidad, precio_unitario, descuento, costo_unitario FROM [$(STG)].stg.csv_ventas_historicas) x)),
       CONVERT(varchar(30), (SELECT CAST(SUM(margen_comercial) AS decimal(18,2)) FROM dw.Fact_Ventas));
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Última ejecución finalizada', 'EXITOSA', estado FROM ctl.Ejecucion_ETL WHERE id_ejecucion = @ult;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Rechazos en el DW en la última ejecución', '0', COUNT(*) FROM ctl.Rechazos_DW WHERE id_ejecucion = @ult;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Control: extraídos = válidos + rechazados + duplicados', '0', COUNT(*) FROM ctl.Control_Carga WHERE id_ejecucion = @ult AND extraidos <> validos + rechazados + duplicados;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Control: válidos = insertados + actualizados + sin cambios', '0', COUNT(*) FROM ctl.Control_Carga WHERE id_ejecucion = @ult AND validos <> insertados + actualizados + sin_cambios;
SELECT CONCAT(prueba, '|', esperado, '|', obtenido) FROM @r ORDER BY n;
