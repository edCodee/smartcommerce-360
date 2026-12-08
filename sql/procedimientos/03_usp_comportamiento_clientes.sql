-- SmartCommerce 360 - Comportamiento comercial de clientes en un periodo
-- Uso: sqlcmd -S localhost -E -I -i sql/procedimientos/03_usp_comportamiento_clientes.sql -v DB="SC360_DW"
-- Ejemplo: EXEC rpt.usp_comportamiento_clientes @fecha_inicio = '2026-03-01', @fecha_fin = '2026-03-31', @orden = 'GASTO', @top = 20;
-- La frecuencia cuenta ventas distintas (sistema de origen + id de venta), no líneas de detalle.
USE [$(DB)];
GO
IF SCHEMA_ID(N'rpt') IS NULL EXEC (N'CREATE SCHEMA rpt');
GO
CREATE OR ALTER PROCEDURE rpt.usp_comportamiento_clientes
    @fecha_inicio date,
    @fecha_fin    date,
    @orden        varchar(12)  = 'GASTO',  -- GASTO | FRECUENCIA | RECENCIA
    @top          int          = NULL,     -- NULL = todos los clientes con compras en el periodo
    @ciudad       nvarchar(50) = NULL      -- opcional
AS
BEGIN
    SET NOCOUNT ON;
    SET @orden = UPPER(LTRIM(RTRIM(@orden)));
    IF @fecha_inicio IS NULL OR @fecha_fin IS NULL THROW 50121, 'Debe indicar @fecha_inicio y @fecha_fin.', 1;
    IF @fecha_inicio > @fecha_fin THROW 50122, '@fecha_inicio no puede ser mayor que @fecha_fin.', 1;
    IF @orden IS NULL OR @orden NOT IN ('GASTO', 'FRECUENCIA', 'RECENCIA') THROW 50123, '@orden debe ser GASTO, FRECUENCIA o RECENCIA.', 1;
    IF @top IS NOT NULL AND (@top < 1 OR @top > 100000) THROW 50124, '@top debe ser NULL o estar entre 1 y 100000.', 1;

    WITH base AS (
        SELECT c.sk_cliente, c.id_cliente, c.nombre, c.edad, c.rango_edad, c.ciudad,
               COUNT(DISTINCT CONCAT(v.sistema_origen, '|', v.id_venta_origen)) AS compras,
               COUNT(*)                     AS lineas,
               SUM(v.cantidad)              AS unidades,
               SUM(v.total_neto)            AS gasto,
               SUM(v.margen_comercial)      AS margen,
               MIN(f.fecha)                 AS primera_compra,
               MAX(f.fecha)                 AS ultima_compra,
               COUNT(DISTINCT v.sk_sucursal) AS sucursales,
               COUNT(DISTINCT v.sk_producto) AS productos_distintos
        FROM dw.Fact_Ventas v
        JOIN dw.Dim_Fecha f   ON f.sk_fecha = v.sk_fecha
        JOIN dw.Dim_Cliente c ON c.sk_cliente = v.sk_cliente
        WHERE f.fecha BETWEEN @fecha_inicio AND @fecha_fin
          AND (@ciudad IS NULL OR c.ciudad = @ciudad)
        GROUP BY c.sk_cliente, c.id_cliente, c.nombre, c.edad, c.rango_edad, c.ciudad
    ),
    r AS (
        SELECT b.*,
               ROW_NUMBER() OVER (ORDER BY CASE @orden WHEN 'FRECUENCIA' THEN CAST(b.compras AS decimal(18,4))
                                                       WHEN 'RECENCIA'   THEN CAST(-DATEDIFF(DAY, b.ultima_compra, @fecha_fin) AS decimal(18,4))
                                                       ELSE b.gasto END DESC,
                                           b.gasto DESC, b.id_cliente) AS posicion
        FROM base b
    )
    SELECT r.posicion, r.id_cliente, r.nombre AS cliente, r.edad, r.rango_edad, r.ciudad,
           r.compras, r.lineas, r.unidades,
           CAST(r.gasto AS decimal(18,2))                          AS gasto_total,
           CAST(r.gasto / NULLIF(r.compras, 0) AS decimal(18,2))   AS ticket_promedio,
           CAST(r.margen AS decimal(18,2))                         AS margen_comercial,
           r.primera_compra, r.ultima_compra,
           DATEDIFF(DAY, r.ultima_compra, @fecha_fin)              AS dias_desde_ultima_compra,
           r.sucursales, r.productos_distintos,
           cp.categoria                                            AS categoria_preferida
    FROM r
    OUTER APPLY (
        SELECT TOP (1) p.nombre_categoria AS categoria
        FROM dw.Fact_Ventas v2
        JOIN dw.Dim_Fecha f2    ON f2.sk_fecha = v2.sk_fecha
        JOIN dw.Dim_Producto p  ON p.sk_producto = v2.sk_producto
        WHERE v2.sk_cliente = r.sk_cliente AND f2.fecha BETWEEN @fecha_inicio AND @fecha_fin
        GROUP BY p.nombre_categoria
        ORDER BY SUM(v2.total_neto) DESC, p.nombre_categoria
    ) cp
    WHERE @top IS NULL OR r.posicion <= @top
    ORDER BY r.posicion
    OPTION (RECOMPILE);
END
GO
