-- SmartCommerce 360 - Verificación de la Staging Area
-- Uso: sqlcmd -S localhost -E -d SC360_Staging -i sql/staging/03_verificar_staging.sql
SET NOCOUNT ON;
PRINT '=== Registros por tabla ===';
SELECT tabla, registros FROM stg.v_conteos ORDER BY tabla;
PRINT '=== Rechazos por fuente y motivo ===';
SELECT fuente, motivo, COUNT(*) AS registros FROM stg.rechazos GROUP BY fuente, motivo ORDER BY fuente, motivo;
PRINT '=== Ultima ejecucion registrada en control_calidad ===';
SELECT c.fuente, c.extraidos, c.duplicados, c.corregidos, c.rechazados, c.validos, c.cargados, c.fecha_registro
FROM stg.control_calidad c
WHERE c.id_ejecucion = (SELECT TOP (1) id_ejecucion FROM stg.control_calidad ORDER BY id_control DESC)
ORDER BY c.fuente;
PRINT '=== Duplicados por fuente ===';
SELECT fuente, COUNT(*) AS registros FROM stg.duplicados GROUP BY fuente ORDER BY fuente;
