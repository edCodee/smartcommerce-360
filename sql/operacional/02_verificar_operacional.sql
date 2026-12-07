-- SmartCommerce 360 - Verificación de la fuente operacional SQL Server
-- Uso: sqlcmd -S localhost -E -d SC360_Operacional -i sql/operacional/02_verificar_operacional.sql
SET NOCOUNT ON;

PRINT '=== Tablas y registros ===';
SELECT t.name AS tabla, SUM(p.rows) AS registros
FROM sys.tables t
JOIN sys.partitions p ON p.object_id = t.object_id AND p.index_id IN (0, 1)
GROUP BY t.name
ORDER BY t.name DESC;

PRINT '=== Columnas y tipos ===';
SELECT c.TABLE_NAME AS tabla, c.COLUMN_NAME AS columna,
       CASE WHEN c.DATA_TYPE IN ('decimal', 'numeric') THEN CONCAT(c.DATA_TYPE, '(', c.NUMERIC_PRECISION, ',', c.NUMERIC_SCALE, ')')
            WHEN c.CHARACTER_MAXIMUM_LENGTH IS NOT NULL THEN CONCAT(c.DATA_TYPE, '(', c.CHARACTER_MAXIMUM_LENGTH, ')')
            ELSE c.DATA_TYPE END AS tipo,
       c.IS_NULLABLE AS admite_nulos
FROM INFORMATION_SCHEMA.COLUMNS c
ORDER BY CASE c.TABLE_NAME WHEN 'ventas' THEN 0 ELSE 1 END, c.ORDINAL_POSITION;

PRINT '=== Claves primarias y foraneas ===';
SELECT tc.TABLE_NAME AS tabla, tc.CONSTRAINT_TYPE AS tipo, k.COLUMN_NAME AS columna, tc.CONSTRAINT_NAME AS restriccion
FROM INFORMATION_SCHEMA.TABLE_CONSTRAINTS tc
JOIN INFORMATION_SCHEMA.KEY_COLUMN_USAGE k ON k.CONSTRAINT_NAME = tc.CONSTRAINT_NAME
ORDER BY tc.TABLE_NAME DESC, tc.CONSTRAINT_TYPE DESC;

SELECT fk.name AS fk, OBJECT_NAME(fk.parent_object_id) AS tabla_hija, OBJECT_NAME(fk.referenced_object_id) AS tabla_padre
FROM sys.foreign_keys fk;

PRINT '=== Restricciones CHECK ===';
SELECT OBJECT_NAME(parent_object_id) AS tabla, definition AS regla FROM sys.check_constraints;

PRINT '=== Integridad local ===';
SELECT 'detalles sin venta' AS control, COUNT(*) AS registros
FROM dbo.detalle_ventas d WHERE NOT EXISTS (SELECT 1 FROM dbo.ventas v WHERE v.id_venta = d.id_venta)
UNION ALL
SELECT 'ventas sin detalle', COUNT(*)
FROM dbo.ventas v WHERE NOT EXISTS (SELECT 1 FROM dbo.detalle_ventas d WHERE d.id_venta = v.id_venta);

PRINT '=== Rangos y dominios ===';
SELECT MIN(fecha) AS fecha_min, MAX(fecha) AS fecha_max,
       COUNT(DISTINCT id_cliente) AS clientes, COUNT(DISTINCT id_sucursal) AS sucursales
FROM dbo.ventas;

SELECT MIN(cantidad) AS cantidad_min, MAX(cantidad) AS cantidad_max,
       MIN(precio_unitario) AS precio_min, MAX(precio_unitario) AS precio_max,
       MIN(descuento) AS descuento_min, MAX(descuento) AS descuento_max,
       COUNT(DISTINCT id_producto) AS productos
FROM dbo.detalle_ventas;

SELECT descuento, COUNT(*) AS lineas FROM dbo.detalle_ventas GROUP BY descuento ORDER BY descuento;

PRINT '=== Lineas por venta ===';
SELECT lineas, COUNT(*) AS ventas
FROM (SELECT id_venta, COUNT(*) AS lineas FROM dbo.detalle_ventas GROUP BY id_venta) x
GROUP BY lineas;

PRINT '=== Muestras ===';
SELECT TOP (3) * FROM dbo.ventas ORDER BY id_venta;
SELECT TOP (3) * FROM dbo.detalle_ventas ORDER BY id_detalle;
