-- SmartCommerce 360 - Validación de los procedimientos contra consultas directas al DW
-- Devuelve: prueba | esperado | obtenido. Los importes agrupados admiten 1 centavo de redondeo por grupo.
-- Uso: sqlcmd -S localhost -E -I -i sql/procedimientos/04_validar_procedimientos.sql -v DB="SC360_DW"
USE [$(DB)];
SET NOCOUNT ON;
DECLARE @r TABLE (n int IDENTITY(1,1), prueba nvarchar(200), esperado nvarchar(60), obtenido nvarchar(60));
DECLARE @ini date, @fin date, @mes_ini date, @mes_fin date;
SELECT @ini = MIN(f.fecha), @fin = MAX(f.fecha) FROM dw.Fact_Ventas v JOIN dw.Dim_Fecha f ON f.sk_fecha = v.sk_fecha;
SET @mes_ini = DATEFROMPARTS(YEAR(DATEADD(MONTH, 3, @ini)), MONTH(DATEADD(MONTH, 3, @ini)), 1);
SET @mes_fin = EOMONTH(@mes_ini);

-- Valores de referencia calculados directamente sobre el DW
DECLARE @neto decimal(18,2), @margen decimal(18,2), @ventas int, @unidades int, @lineas int, @clientes int;
SELECT @neto = CAST(SUM(total_neto) AS decimal(18,2)), @margen = CAST(SUM(margen_comercial) AS decimal(18,2)),
       @ventas = COUNT(DISTINCT CONCAT(sistema_origen, '|', id_venta_origen)), @unidades = SUM(cantidad),
       @lineas = COUNT(*), @clientes = COUNT(DISTINCT sk_cliente)
FROM dw.Fact_Ventas;

-- 1) rpt.usp_ventas_por_rango
CREATE TABLE #v (periodo varchar(10), ventas int, lineas int, unidades int, total_bruto decimal(18,2), descuentos decimal(18,2), ingresos_netos decimal(18,2),
                 costo_total decimal(18,2), margen_comercial decimal(18,2), margen_pct decimal(9,2), ticket_promedio decimal(18,2), clientes int);
INSERT INTO #v EXEC rpt.usp_ventas_por_rango @ini, @fin, 'TOTAL';
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Ventas por rango (TOTAL): ingresos netos = DW', @neto, ingresos_netos FROM #v;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Ventas por rango (TOTAL): margen comercial = DW', @margen, margen_comercial FROM #v;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Ventas por rango (TOTAL): ventas distintas = DW', @ventas, ventas FROM #v;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Ventas por rango (TOTAL): unidades = DW', @unidades, unidades FROM #v;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Ventas por rango (TOTAL): clientes = DW', @clientes, clientes FROM #v;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Ventas por rango (TOTAL): descuentos = bruto - neto', CONVERT(varchar(30), total_bruto - ingresos_netos), descuentos FROM #v;
DELETE FROM #v;
INSERT INTO #v EXEC rpt.usp_ventas_por_rango @ini, @fin, 'MES';
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Ventas por rango (MES): meses con ventas', (SELECT COUNT(DISTINCT f.anio_mes) FROM dw.Fact_Ventas v JOIN dw.Dim_Fecha f ON f.sk_fecha = v.sk_fecha), COUNT(*) FROM #v;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Ventas por rango (MES): suma de meses = total (redondeo)', 'SI', IIF(ABS(SUM(ingresos_netos) - @neto) <= 0.01 * COUNT(*), 'SI', 'NO') FROM #v;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Ventas por rango (MES): suma de ventas mensuales = total', @ventas, SUM(ventas) FROM #v;
DELETE FROM #v;
INSERT INTO #v EXEC rpt.usp_ventas_por_rango @ini, @fin, 'DIA';
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Ventas por rango (DIA): suma de unidades diarias = total', @unidades, SUM(unidades) FROM #v;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Ventas por rango (DIA): suma de líneas diarias = total', @lineas, SUM(lineas) FROM #v;
DELETE FROM #v;
DECLARE @s varchar(12);
DECLARE cur CURSOR LOCAL FAST_FORWARD FOR SELECT id_sucursal FROM dw.Dim_Sucursal WHERE sk_sucursal > 0;
OPEN cur; FETCH NEXT FROM cur INTO @s;
WHILE @@FETCH_STATUS = 0 BEGIN INSERT INTO #v EXEC rpt.usp_ventas_por_rango @ini, @fin, 'TOTAL', @s; FETCH NEXT FROM cur INTO @s; END
CLOSE cur; DEALLOCATE cur;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Ventas por rango (filtro sucursal): suma de sucursales = total de ventas', @ventas, SUM(ventas) FROM #v;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Ventas por rango (filtro sucursal): suma de ingresos = total (redondeo)', 'SI', IIF(ABS(SUM(ingresos_netos) - @neto) <= 0.01 * COUNT(*), 'SI', 'NO') FROM #v;
DELETE FROM #v;
INSERT INTO #v EXEC rpt.usp_ventas_por_rango @ini, @fin, 'TOTAL', NULL, 'ODOO';
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Ventas por rango (filtro sistema ODOO): líneas', (SELECT COUNT(*) FROM dw.Fact_Ventas WHERE sistema_origen = 'ODOO'), lineas FROM #v;
DELETE FROM #v;
INSERT INTO #v EXEC rpt.usp_ventas_por_rango @mes_ini, @mes_fin, 'TOTAL';
INSERT INTO @r (prueba, esperado, obtenido)
SELECT N'Ventas por rango (un mes): ingresos netos = DW',
       (SELECT CAST(SUM(v.total_neto) AS decimal(18,2)) FROM dw.Fact_Ventas v JOIN dw.Dim_Fecha f ON f.sk_fecha = v.sk_fecha WHERE f.fecha BETWEEN @mes_ini AND @mes_fin),
       ingresos_netos FROM #v;

-- 2) rpt.usp_ranking_productos
CREATE TABLE #p (posicion bigint, id_producto varchar(12), producto nvarchar(100), categoria nvarchar(60), unidades int, ingresos_netos decimal(18,2),
                 margen_comercial decimal(18,2), margen_pct decimal(9,2), ventas int, participacion_pct decimal(9,2));
INSERT INTO #p EXEC rpt.usp_ranking_productos @ini, @fin, 'INGRESOS', 1000;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Ranking (INGRESOS): productos con ventas', (SELECT COUNT(DISTINCT sk_producto) FROM dw.Fact_Ventas), COUNT(*) FROM #p;
INSERT INTO @r (prueba, esperado, obtenido)
SELECT N'Ranking (INGRESOS): ingresos del puesto 1 = máximo del DW',
       (SELECT TOP (1) CAST(SUM(total_neto) AS decimal(18,2)) FROM dw.Fact_Ventas GROUP BY sk_producto ORDER BY SUM(total_neto) DESC),
       (SELECT MAX(ingresos_netos) FROM #p WHERE posicion = 1);
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Ranking (INGRESOS): suma de productos = total (redondeo)', 'SI', IIF(ABS(SUM(ingresos_netos) - @neto) <= 0.01 * COUNT(*), 'SI', 'NO') FROM #p;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Ranking (INGRESOS): participación suma 100 %', 'SI', IIF(ABS(SUM(participacion_pct) - 100) <= 0.5, 'SI', 'NO') FROM #p;
INSERT INTO @r (prueba, esperado, obtenido)
SELECT N'Ranking (INGRESOS): orden descendente', '0', COUNT(*) FROM #p a JOIN #p b ON b.posicion > a.posicion WHERE b.ingresos_netos > a.ingresos_netos;
DELETE FROM #p;
INSERT INTO #p EXEC rpt.usp_ranking_productos @ini, @fin, 'UNIDADES', 1000;
INSERT INTO @r (prueba, esperado, obtenido)
SELECT N'Ranking (UNIDADES): unidades del puesto 1 = máximo del DW',
       (SELECT TOP (1) SUM(cantidad) FROM dw.Fact_Ventas GROUP BY sk_producto ORDER BY SUM(cantidad) DESC),
       (SELECT MAX(unidades) FROM #p WHERE posicion = 1);
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Ranking (UNIDADES): suma de unidades = total', @unidades, SUM(unidades) FROM #p;
DELETE FROM #p;
INSERT INTO #p EXEC rpt.usp_ranking_productos @ini, @fin, 'INGRESOS', 5;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Ranking (@top = 5): al menos 5 filas y todas con posición <= 5', 'SI', IIF(COUNT(*) >= 5 AND MAX(posicion) <= 5, 'SI', 'NO') FROM #p;
DELETE FROM #p;
DECLARE @cat varchar(12) = (SELECT TOP (1) id_categoria FROM dw.Dim_Producto WHERE sk_producto > 0 ORDER BY id_categoria);
INSERT INTO #p EXEC rpt.usp_ranking_productos @ini, @fin, 'INGRESOS', 1000, @cat;
INSERT INTO @r (prueba, esperado, obtenido)
SELECT N'Ranking (filtro categoría): productos de la categoría',
       (SELECT COUNT(DISTINCT v.sk_producto) FROM dw.Fact_Ventas v JOIN dw.Dim_Producto p ON p.sk_producto = v.sk_producto WHERE p.id_categoria = @cat),
       COUNT(*) FROM #p;

-- 3) rpt.usp_comportamiento_clientes
CREATE TABLE #c (posicion bigint, id_cliente varchar(12), cliente nvarchar(100), edad int, rango_edad varchar(11), ciudad nvarchar(50), compras int, lineas int, unidades int,
                 gasto_total decimal(18,2), ticket_promedio decimal(18,2), margen_comercial decimal(18,2), primera_compra date, ultima_compra date,
                 dias_desde_ultima_compra int, sucursales int, productos_distintos int, categoria_preferida nvarchar(60));
INSERT INTO #c EXEC rpt.usp_comportamiento_clientes @ini, @fin, 'GASTO';
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Clientes: clientes con compras = DW', @clientes, COUNT(*) FROM #c;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Clientes: suma de compras = ventas distintas del DW', @ventas, SUM(compras) FROM #c;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Clientes: suma de gasto = ingresos netos (redondeo)', 'SI', IIF(ABS(SUM(gasto_total) - @neto) <= 0.01 * COUNT(*), 'SI', 'NO') FROM #c;
INSERT INTO @r (prueba, esperado, obtenido)
SELECT N'Clientes (GASTO): gasto del puesto 1 = máximo del DW',
       (SELECT TOP (1) CAST(SUM(total_neto) AS decimal(18,2)) FROM dw.Fact_Ventas GROUP BY sk_cliente ORDER BY SUM(total_neto) DESC),
       (SELECT gasto_total FROM #c WHERE posicion = 1);
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Clientes: categoría preferida informada', '0', COUNT(*) FROM #c WHERE categoria_preferida IS NULL;
DELETE FROM #c;
INSERT INTO #c EXEC rpt.usp_comportamiento_clientes @ini, @fin, 'FRECUENCIA', 1;
INSERT INTO @r (prueba, esperado, obtenido)
SELECT N'Clientes (FRECUENCIA): compras del puesto 1 = máximo del DW',
       (SELECT TOP (1) COUNT(DISTINCT CONCAT(sistema_origen, '|', id_venta_origen)) FROM dw.Fact_Ventas GROUP BY sk_cliente ORDER BY COUNT(DISTINCT CONCAT(sistema_origen, '|', id_venta_origen)) DESC),
       compras FROM #c;
DELETE FROM #c;
INSERT INTO #c EXEC rpt.usp_comportamiento_clientes @ini, @fin, 'RECENCIA', 1;
INSERT INTO @r (prueba, esperado, obtenido) SELECT N'Clientes (RECENCIA): puesto 1 compró el último día', CONVERT(char(10), @fin, 23), CONVERT(char(10), ultima_compra, 23) FROM #c;
DELETE FROM #c;
DECLARE @ciudad nvarchar(50) = (SELECT TOP (1) ciudad FROM dw.Dim_Cliente WHERE sk_cliente > 0 ORDER BY ciudad);
INSERT INTO #c EXEC rpt.usp_comportamiento_clientes @ini, @fin, 'GASTO', NULL, @ciudad;
INSERT INTO @r (prueba, esperado, obtenido)
SELECT N'Clientes (filtro ciudad): clientes con compras de la ciudad',
       (SELECT COUNT(DISTINCT v.sk_cliente) FROM dw.Fact_Ventas v JOIN dw.Dim_Cliente c ON c.sk_cliente = v.sk_cliente WHERE c.ciudad = @ciudad),
       COUNT(*) FROM #c;
DELETE FROM #c;
INSERT INTO #c EXEC rpt.usp_comportamiento_clientes @mes_ini, @mes_fin, 'GASTO';
INSERT INTO @r (prueba, esperado, obtenido)
SELECT N'Clientes (un mes): clientes con compras en el mes',
       (SELECT COUNT(DISTINCT v.sk_cliente) FROM dw.Fact_Ventas v JOIN dw.Dim_Fecha f ON f.sk_fecha = v.sk_fecha WHERE f.fecha BETWEEN @mes_ini AND @mes_fin),
       COUNT(*) FROM #c;

-- 4) Validación de parámetros (se esperan los códigos de error documentados)
BEGIN TRY EXEC rpt.usp_ventas_por_rango @fin, @ini, 'MES'; INSERT INTO @r (prueba, esperado, obtenido) VALUES (N'Parámetros: ventas con fecha inicial mayor que la final', '50102', 'sin error'); END TRY
BEGIN CATCH INSERT INTO @r (prueba, esperado, obtenido) VALUES (N'Parámetros: ventas con fecha inicial mayor que la final', '50102', CONVERT(varchar(10), ERROR_NUMBER())); END CATCH;
BEGIN TRY EXEC rpt.usp_ventas_por_rango @ini, @fin, 'SEMANA'; INSERT INTO @r (prueba, esperado, obtenido) VALUES (N'Parámetros: agrupación no válida', '50103', 'sin error'); END TRY
BEGIN CATCH INSERT INTO @r (prueba, esperado, obtenido) VALUES (N'Parámetros: agrupación no válida', '50103', CONVERT(varchar(10), ERROR_NUMBER())); END CATCH;
BEGIN TRY EXEC rpt.usp_ranking_productos @ini, @fin, 'MARGEN'; INSERT INTO @r (prueba, esperado, obtenido) VALUES (N'Parámetros: criterio de ranking no válido', '50113', 'sin error'); END TRY
BEGIN CATCH INSERT INTO @r (prueba, esperado, obtenido) VALUES (N'Parámetros: criterio de ranking no válido', '50113', CONVERT(varchar(10), ERROR_NUMBER())); END CATCH;
BEGIN TRY EXEC rpt.usp_ranking_productos @ini, @fin, 'INGRESOS', 0; INSERT INTO @r (prueba, esperado, obtenido) VALUES (N'Parámetros: @top fuera de rango', '50114', 'sin error'); END TRY
BEGIN CATCH INSERT INTO @r (prueba, esperado, obtenido) VALUES (N'Parámetros: @top fuera de rango', '50114', CONVERT(varchar(10), ERROR_NUMBER())); END CATCH;
BEGIN TRY EXEC rpt.usp_comportamiento_clientes NULL, @fin; INSERT INTO @r (prueba, esperado, obtenido) VALUES (N'Parámetros: clientes sin fecha inicial', '50121', 'sin error'); END TRY
BEGIN CATCH INSERT INTO @r (prueba, esperado, obtenido) VALUES (N'Parámetros: clientes sin fecha inicial', '50121', CONVERT(varchar(10), ERROR_NUMBER())); END CATCH;
BEGIN TRY EXEC rpt.usp_comportamiento_clientes @ini, @fin, 'EDAD'; INSERT INTO @r (prueba, esperado, obtenido) VALUES (N'Parámetros: orden de clientes no válido', '50123', 'sin error'); END TRY
BEGIN CATCH INSERT INTO @r (prueba, esperado, obtenido) VALUES (N'Parámetros: orden de clientes no válido', '50123', CONVERT(varchar(10), ERROR_NUMBER())); END CATCH;

SELECT CONCAT(prueba, '|', esperado, '|', obtenido) FROM @r ORDER BY n;
