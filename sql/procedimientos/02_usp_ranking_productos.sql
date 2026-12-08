-- SmartCommerce 360 - Ranking de productos según ingresos o unidades vendidas
-- Uso: sqlcmd -S localhost -E -I -i sql/procedimientos/02_usp_ranking_productos.sql -v DB="SC360_DW"
-- Ejemplo: EXEC rpt.usp_ranking_productos @fecha_inicio = '2026-01-01', @fecha_fin = '2026-06-30', @criterio = 'UNIDADES', @top = 10;
USE [$(DB)];
GO
IF SCHEMA_ID(N'rpt') IS NULL EXEC (N'CREATE SCHEMA rpt');
GO
CREATE OR ALTER PROCEDURE rpt.usp_ranking_productos
    @fecha_inicio date,
    @fecha_fin    date,
    @criterio     varchar(10) = 'INGRESOS',  -- INGRESOS | UNIDADES
    @top          int         = 10,          -- 1 a 1000 (los empates comparten posición)
    @id_categoria varchar(12) = NULL,        -- opcional
    @id_sucursal  varchar(12) = NULL         -- opcional
AS
BEGIN
    SET NOCOUNT ON;
    SET @criterio = UPPER(LTRIM(RTRIM(@criterio)));
    IF @fecha_inicio IS NULL OR @fecha_fin IS NULL THROW 50111, 'Debe indicar @fecha_inicio y @fecha_fin.', 1;
    IF @fecha_inicio > @fecha_fin THROW 50112, '@fecha_inicio no puede ser mayor que @fecha_fin.', 1;
    IF @criterio IS NULL OR @criterio NOT IN ('INGRESOS', 'UNIDADES') THROW 50113, '@criterio debe ser INGRESOS o UNIDADES.', 1;
    IF @top IS NULL OR @top < 1 OR @top > 1000 THROW 50114, '@top debe estar entre 1 y 1000.', 1;

    WITH base AS (
        SELECT p.id_producto, p.nombre, p.nombre_categoria,
               SUM(v.cantidad)                                                   AS unidades,
               SUM(v.total_neto)                                                 AS ingresos,
               SUM(v.margen_comercial)                                           AS margen,
               COUNT(DISTINCT CONCAT(v.sistema_origen, '|', v.id_venta_origen))  AS ventas
        FROM dw.Fact_Ventas v
        JOIN dw.Dim_Fecha f    ON f.sk_fecha = v.sk_fecha
        JOIN dw.Dim_Producto p ON p.sk_producto = v.sk_producto
        JOIN dw.Dim_Sucursal s ON s.sk_sucursal = v.sk_sucursal
        WHERE f.fecha BETWEEN @fecha_inicio AND @fecha_fin
          AND (@id_categoria IS NULL OR p.id_categoria = @id_categoria)
          AND (@id_sucursal IS NULL OR s.id_sucursal = @id_sucursal)
        GROUP BY p.id_producto, p.nombre, p.nombre_categoria
    ),
    r AS (
        SELECT b.*,
               RANK() OVER (ORDER BY CASE WHEN @criterio = 'UNIDADES' THEN CAST(b.unidades AS decimal(18,4)) ELSE b.ingresos END DESC) AS posicion,
               SUM(b.ingresos) OVER () AS ingresos_totales,
               SUM(b.unidades) OVER () AS unidades_totales
        FROM base b
    )
    SELECT posicion, id_producto, nombre AS producto, nombre_categoria AS categoria, unidades,
           CAST(ingresos AS decimal(18,2))                                     AS ingresos_netos,
           CAST(margen AS decimal(18,2))                                       AS margen_comercial,
           CAST(100.0 * margen / NULLIF(ingresos, 0) AS decimal(9,2))          AS margen_pct,
           ventas,
           CAST(100.0 * CASE WHEN @criterio = 'UNIDADES' THEN CAST(unidades AS decimal(18,4)) / NULLIF(unidades_totales, 0)
                             ELSE ingresos / NULLIF(ingresos_totales, 0) END AS decimal(9,2)) AS participacion_pct
    FROM r
    WHERE posicion <= @top
    ORDER BY posicion, id_producto
    OPTION (RECOMPILE);
END
GO
