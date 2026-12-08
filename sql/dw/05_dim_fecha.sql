-- SmartCommerce 360 - Carga de Dim_Fecha (calendario continuo, nombres en español, independiente de SET LANGUAGE/DATEFIRST)
-- Agrega solo las fechas que faltan del rango. dia_semana: 1 = lunes ... 7 = domingo.
-- Uso: sqlcmd -S localhost -E -I -i sql/dw/05_dim_fecha.sql -v DB="SC360_DW" FECHA_INICIO="2025-01-01" FECHA_FIN="2027-12-31"
USE [$(DB)];
GO
SET NOCOUNT ON;
DECLARE @ini date = '$(FECHA_INICIO)', @fin date = '$(FECHA_FIN)';
IF @fin < @ini THROW 50010, 'FECHA_FIN debe ser mayor o igual que FECHA_INICIO', 1;
WITH n AS (
    SELECT TOP (DATEDIFF(DAY, @ini, @fin) + 1) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS i
    FROM sys.all_objects a CROSS JOIN sys.all_objects b
)
INSERT INTO dw.Dim_Fecha (sk_fecha, fecha, anio, semestre, trimestre, mes, nombre_mes, nombre_mes_corto, etiqueta_mes, anio_mes, dia, dia_semana, nombre_dia, semana_iso, es_fin_de_semana)
SELECT CONVERT(int, CONVERT(char(8), d.fecha, 112)),
       d.fecha,
       YEAR(d.fecha),
       CASE WHEN MONTH(d.fecha) <= 6 THEN 1 ELSE 2 END,
       DATEPART(QUARTER, d.fecha),
       MONTH(d.fecha),
       CHOOSE(MONTH(d.fecha), N'Enero', N'Febrero', N'Marzo', N'Abril', N'Mayo', N'Junio', N'Julio', N'Agosto', N'Septiembre', N'Octubre', N'Noviembre', N'Diciembre'),
       CHOOSE(MONTH(d.fecha), N'Ene', N'Feb', N'Mar', N'Abr', N'May', N'Jun', N'Jul', N'Ago', N'Sep', N'Oct', N'Nov', N'Dic'),
       CONCAT(CHOOSE(MONTH(d.fecha), N'Ene', N'Feb', N'Mar', N'Abr', N'May', N'Jun', N'Jul', N'Ago', N'Sep', N'Oct', N'Nov', N'Dic'), N' ', YEAR(d.fecha)),
       CONVERT(char(7), d.fecha, 126),
       DAY(d.fecha),
       s.dia_semana,
       CHOOSE(s.dia_semana, N'Lunes', N'Martes', N'Miércoles', N'Jueves', N'Viernes', N'Sábado', N'Domingo'),
       DATEPART(ISO_WEEK, d.fecha),
       CASE WHEN s.dia_semana >= 6 THEN 1 ELSE 0 END
FROM n
CROSS APPLY (SELECT DATEADD(DAY, n.i, @ini) AS fecha) d
CROSS APPLY (SELECT (DATEDIFF(DAY, '19000101', d.fecha) % 7) + 1 AS dia_semana) s
WHERE NOT EXISTS (SELECT 1 FROM dw.Dim_Fecha f WHERE f.fecha = d.fecha);
PRINT CONCAT('Dim_Fecha: ', @@ROWCOUNT, ' fechas nuevas.');
GO
