-- SmartCommerce 360 - Ventas e ingresos netos por rango de fechas
-- Uso: sqlcmd -S localhost -E -I -i sql/procedimientos/01_usp_ventas_por_rango.sql -v DB="SC360_DW"
-- Ejemplo: EXEC rpt.usp_ventas_por_rango @fecha_inicio = '2026-01-01', @fecha_fin = '2026-03-31', @agrupacion = 'MES';
USE [$(DB)];
GO
IF SCHEMA_ID(N'rpt') IS NULL EXEC (N'CREATE SCHEMA rpt');
GO
CREATE OR ALTER PROCEDURE rpt.usp_ventas_por_rango
    @fecha_inicio   date,
    @fecha_fin      date,
    @agrupacion     varchar(10) = 'MES',   -- DIA | MES | TOTAL
    @id_sucursal    varchar(12) = NULL,    -- opcional
    @sistema_origen varchar(10) = NULL     -- opcional: ODOO | SQLSERVER | CSV
AS
BEGIN
    SET NOCOUNT ON;
    SET @agrupacion = UPPER(LTRIM(RTRIM(@agrupacion)));
    IF @fecha_inicio IS NULL OR @fecha_fin IS NULL THROW 50101, 'Debe indicar @fecha_inicio y @fecha_fin.', 1;
    IF @fecha_inicio > @fecha_fin THROW 50102, '@fecha_inicio no puede ser mayor que @fecha_fin.', 1;
    IF @agrupacion IS NULL OR @agrupacion NOT IN ('DIA', 'MES', 'TOTAL') THROW 50103, '@agrupacion debe ser DIA, MES o TOTAL.', 1;
    IF @sistema_origen IS NOT NULL AND @sistema_origen NOT IN ('ODOO', 'SQLSERVER', 'CSV') THROW 50104, '@sistema_origen debe ser ODOO, SQLSERVER o CSV.', 1;

    SELECT CASE @agrupacion WHEN 'DIA' THEN CONVERT(varchar(10), f.fecha, 23) WHEN 'MES' THEN CONVERT(varchar(10), f.anio_mes) ELSE 'TOTAL' END AS periodo,
           COUNT(DISTINCT CONCAT(v.sistema_origen, '|', v.id_venta_origen))                     AS ventas,
           COUNT(*)                                                                               AS lineas,
           SUM(v.cantidad)                                                                        AS unidades,
           CAST(SUM(v.total_bruto) AS decimal(18,2))                                              AS total_bruto,
           CAST(SUM(v.total_bruto) - SUM(v.total_neto) AS decimal(18,2))                          AS descuentos,
           CAST(SUM(v.total_neto) AS decimal(18,2))                                               AS ingresos_netos,
           CAST(SUM(v.costo_total) AS decimal(18,2))                                              AS costo_total,
           CAST(SUM(v.margen_comercial) AS decimal(18,2))                                         AS margen_comercial,
           CAST(100.0 * SUM(v.margen_comercial) / NULLIF(SUM(v.total_neto), 0) AS decimal(9,2))  AS margen_pct,
           CAST(SUM(v.total_neto) / NULLIF(COUNT(DISTINCT CONCAT(v.sistema_origen, '|', v.id_venta_origen)), 0) AS decimal(18,2)) AS ticket_promedio,
           COUNT(DISTINCT v.sk_cliente)                                                           AS clientes
    FROM dw.Fact_Ventas v
    JOIN dw.Dim_Fecha f    ON f.sk_fecha = v.sk_fecha
    JOIN dw.Dim_Sucursal s ON s.sk_sucursal = v.sk_sucursal
    WHERE f.fecha BETWEEN @fecha_inicio AND @fecha_fin
      AND (@id_sucursal IS NULL OR s.id_sucursal = @id_sucursal)
      AND (@sistema_origen IS NULL OR v.sistema_origen = @sistema_origen)
    GROUP BY CASE @agrupacion WHEN 'DIA' THEN CONVERT(varchar(10), f.fecha, 23) WHEN 'MES' THEN CONVERT(varchar(10), f.anio_mes) ELSE 'TOTAL' END
    ORDER BY periodo
    OPTION (RECOMPILE);
END
GO
