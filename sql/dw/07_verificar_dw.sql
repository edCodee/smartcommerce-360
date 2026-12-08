-- SmartCommerce 360 - Verificación del Data Warehouse (para SSMS o sqlcmd)
-- Uso: sqlcmd -S localhost -E -d SC360_DW -i sql/dw/07_verificar_dw.sql
SET NOCOUNT ON;
PRINT '=== Tablas y registros ===';
SELECT CONCAT(s.name, '.', t.name) AS tabla, SUM(p.rows) AS registros
FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id
JOIN sys.partitions p ON p.object_id = t.object_id AND p.index_id IN (0, 1)
WHERE s.name IN ('dw', 'ctl') GROUP BY s.name, t.name ORDER BY s.name DESC, t.name;

PRINT '=== Restricciones por tabla ===';
SELECT CONCAT(OBJECT_SCHEMA_NAME(parent_object_id), '.', OBJECT_NAME(parent_object_id)) AS tabla,
       SUM(IIF(type = 'PK', 1, 0)) AS pk, SUM(IIF(type = 'F', 1, 0)) AS fk, SUM(IIF(type = 'UQ', 1, 0)) AS uq, SUM(IIF(type = 'C', 1, 0)) AS chk
FROM sys.objects WHERE type IN ('PK', 'F', 'UQ', 'C') AND OBJECT_SCHEMA_NAME(parent_object_id) IN ('dw', 'ctl')
GROUP BY parent_object_id ORDER BY 1;

PRINT '=== Medidas calculadas de Fact_Ventas ===';
SELECT c.name AS columna, cc.definition AS formula
FROM sys.computed_columns cc JOIN sys.columns c ON c.object_id = cc.object_id AND c.column_id = cc.column_id
WHERE cc.object_id = OBJECT_ID('dw.Fact_Ventas');

PRINT '=== Dim_Fecha ===';
SELECT COUNT(*) AS fechas, MIN(fecha) AS desde, MAX(fecha) AS hasta FROM dw.Dim_Fecha;

PRINT '=== Miembros desconocidos ===';
SELECT 'Dim_Cliente' AS dimension, COUNT(*) AS filas FROM dw.Dim_Cliente WHERE sk_cliente = -1
UNION ALL SELECT 'Dim_Producto', COUNT(*) FROM dw.Dim_Producto WHERE sk_producto = -1
UNION ALL SELECT 'Dim_Sucursal', COUNT(*) FROM dw.Dim_Sucursal WHERE sk_sucursal = -1;
