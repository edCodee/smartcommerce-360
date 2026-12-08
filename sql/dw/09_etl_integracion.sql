-- SmartCommerce 360 - Integración en el DW (la orquesta el paquete SSIS)
-- Carga incremental por comparación de claves de negocio:
--   dimensiones: MERGE por clave de negocio; se actualiza solo si cambia hash_atributos (SCD tipo 1)
--   hechos: se inserta lo que no existe (sistema_origen + id_detalle_origen) y se actualiza lo que cambió
-- Uso: sqlcmd -S localhost -E -I -i sql/dw/09_etl_integracion.sql -v DB="SC360_DW" STG="SC360_Staging"
USE [$(DB)];
GO
IF SCHEMA_ID(N'etl') IS NULL EXEC (N'CREATE SCHEMA etl');
GO
-- Tabla de aterrizaje del flujo de datos de SSIS (fuente operacional). Se vacía al iniciar cada ejecución.
IF OBJECT_ID(N'etl.ventas_sqlserver', N'U') IS NULL
CREATE TABLE etl.ventas_sqlserver (
    id_detalle       varchar(20)   NULL,
    id_venta         varchar(20)   NULL,
    id_cliente       varchar(12)   NULL,
    id_sucursal      varchar(12)   NULL,
    fecha            date          NULL,
    id_producto      varchar(12)   NULL,
    cantidad         int           NULL,
    precio_unitario  decimal(12,2) NULL,
    descuento        decimal(5,2)  NULL,
    costo_unitario   decimal(12,2) NULL,
    fecha_extraccion datetime2(0)  NOT NULL CONSTRAINT DF_etl_ventas_sqlserver_fe DEFAULT SYSDATETIME()
);
GO
CREATE OR ALTER FUNCTION etl.fn_ejecucion_actual()
RETURNS int
AS
BEGIN
    RETURN (SELECT TOP (1) id_ejecucion FROM ctl.Ejecucion_ETL WHERE estado = 'EN CURSO' ORDER BY id_ejecucion DESC);
END
GO
-- 1) Abre una ejecución (INICIAL si Fact_Ventas está vacía, INCREMENTAL si no) y vacía el aterrizaje
CREATE OR ALTER PROCEDURE etl.usp_iniciar_ejecucion
    @proceso varchar(60) = 'SC360_Carga_DW'
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE ctl.Ejecucion_ETL SET estado = 'FALLIDA', fin = SYSDATETIME(), mensaje = N'Ejecución anterior sin finalizar' WHERE estado = 'EN CURSO';
    DECLARE @tipo varchar(12) = CASE WHEN EXISTS (SELECT 1 FROM dw.Fact_Ventas) THEN 'INCREMENTAL' ELSE 'INICIAL' END;
    INSERT INTO ctl.Ejecucion_ETL (proceso, tipo_carga) VALUES (@proceso, @tipo);
    DECLARE @id int = SCOPE_IDENTITY();
    TRUNCATE TABLE etl.ventas_sqlserver;
    SELECT @id AS id_ejecucion, @tipo AS tipo_carga;
END
GO
-- 2) Dimensiones desde los maestros de Odoo en staging
CREATE OR ALTER PROCEDURE etl.usp_cargar_dimensiones
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @id int = etl.fn_ejecucion_actual();
    IF @id IS NULL THROW 50020, 'No hay una ejecución EN CURSO: ejecutar etl.usp_iniciar_ejecucion.', 1;
    IF NOT EXISTS (SELECT 1 FROM [$(STG)].stg.odoo_clientes) THROW 50021, 'Staging de Odoo vacío: ejecutar primero el workflow de KNIME.', 1;
    DECLARE @acc TABLE (accion nvarchar(10));
    DECLARE @ext int, @rech int;

    BEGIN TRANSACTION;

    -- Dim_Cliente
    SELECT @ext = COUNT(*) FROM [$(STG)].stg.odoo_clientes;
    MERGE dw.Dim_Cliente AS d
    USING (SELECT id_cliente, nombre, edad, ciudad FROM [$(STG)].stg.odoo_clientes) AS s
       ON d.id_cliente = s.id_cliente
    WHEN MATCHED AND d.hash_atributos <> CAST(HASHBYTES('SHA2_256', CONCAT(s.nombre, N'|', s.edad, N'|', s.ciudad)) AS binary(32)) THEN
        UPDATE SET d.nombre = s.nombre, d.edad = s.edad, d.ciudad = s.ciudad, d.fecha_actualizacion = SYSDATETIME()
    WHEN NOT MATCHED BY TARGET THEN
        INSERT (id_cliente, nombre, edad, ciudad) VALUES (s.id_cliente, s.nombre, s.edad, s.ciudad)
    OUTPUT $action INTO @acc (accion);
    INSERT INTO ctl.Control_Carga (id_ejecucion, fuente, destino, extraidos, validos, insertados, actualizados, sin_cambios)
    SELECT @id, 'ODOO', 'dw.Dim_Cliente', @ext, @ext, ISNULL(SUM(IIF(accion = 'INSERT', 1, 0)), 0), ISNULL(SUM(IIF(accion = 'UPDATE', 1, 0)), 0), @ext - COUNT(*) FROM @acc;

    -- Dim_Producto (con la categoría incorporada)
    DELETE FROM @acc;
    SELECT @ext = COUNT(*) FROM [$(STG)].stg.odoo_productos;
    INSERT INTO ctl.Rechazos_DW (id_ejecucion, fuente, destino, clave_negocio, motivo)
    SELECT @id, 'ODOO', 'dw.Dim_Producto', p.id_producto, N'Categoría inexistente'
    FROM [$(STG)].stg.odoo_productos p
    LEFT JOIN [$(STG)].stg.odoo_categorias c ON c.id_categoria = p.id_categoria
    WHERE c.id_categoria IS NULL;
    SET @rech = @@ROWCOUNT;
    MERGE dw.Dim_Producto AS d
    USING (SELECT p.id_producto, p.nombre, p.id_categoria, c.nombre AS nombre_categoria, p.precio, p.costo
           FROM [$(STG)].stg.odoo_productos p
           JOIN [$(STG)].stg.odoo_categorias c ON c.id_categoria = p.id_categoria) AS s
       ON d.id_producto = s.id_producto
    WHEN MATCHED AND d.hash_atributos <> CAST(HASHBYTES('SHA2_256', CONCAT(s.nombre, N'|', s.id_categoria, N'|', s.nombre_categoria, N'|', s.precio, N'|', s.costo)) AS binary(32)) THEN
        UPDATE SET d.nombre = s.nombre, d.id_categoria = s.id_categoria, d.nombre_categoria = s.nombre_categoria,
                   d.precio_lista = s.precio, d.costo_lista = s.costo, d.fecha_actualizacion = SYSDATETIME()
    WHEN NOT MATCHED BY TARGET THEN
        INSERT (id_producto, nombre, id_categoria, nombre_categoria, precio_lista, costo_lista)
        VALUES (s.id_producto, s.nombre, s.id_categoria, s.nombre_categoria, s.precio, s.costo)
    OUTPUT $action INTO @acc (accion);
    INSERT INTO ctl.Control_Carga (id_ejecucion, fuente, destino, extraidos, rechazados, validos, insertados, actualizados, sin_cambios)
    SELECT @id, 'ODOO', 'dw.Dim_Producto', @ext, @rech, @ext - @rech, ISNULL(SUM(IIF(accion = 'INSERT', 1, 0)), 0), ISNULL(SUM(IIF(accion = 'UPDATE', 1, 0)), 0), (@ext - @rech) - COUNT(*) FROM @acc;

    -- Dim_Sucursal
    DELETE FROM @acc;
    SELECT @ext = COUNT(*) FROM [$(STG)].stg.odoo_sucursales;
    MERGE dw.Dim_Sucursal AS d
    USING (SELECT id_sucursal, nombre, ciudad FROM [$(STG)].stg.odoo_sucursales) AS s
       ON d.id_sucursal = s.id_sucursal
    WHEN MATCHED AND d.hash_atributos <> CAST(HASHBYTES('SHA2_256', CONCAT(s.nombre, N'|', s.ciudad)) AS binary(32)) THEN
        UPDATE SET d.nombre = s.nombre, d.ciudad = s.ciudad, d.fecha_actualizacion = SYSDATETIME()
    WHEN NOT MATCHED BY TARGET THEN
        INSERT (id_sucursal, nombre, ciudad) VALUES (s.id_sucursal, s.nombre, s.ciudad)
    OUTPUT $action INTO @acc (accion);
    INSERT INTO ctl.Control_Carga (id_ejecucion, fuente, destino, extraidos, validos, insertados, actualizados, sin_cambios)
    SELECT @id, 'ODOO', 'dw.Dim_Sucursal', @ext, @ext, ISNULL(SUM(IIF(accion = 'INSERT', 1, 0)), 0), ISNULL(SUM(IIF(accion = 'UPDATE', 1, 0)), 0), @ext - COUNT(*) FROM @acc;

    COMMIT TRANSACTION;
    SELECT destino, extraidos, rechazados, insertados, actualizados, sin_cambios FROM ctl.Control_Carga WHERE id_ejecucion = @id AND destino LIKE 'dw.Dim%';
END
GO
-- 3) Fact_Ventas: integra Odoo + SQL Server operacional + CSV, homologa tipos y textos, valida relaciones
CREATE OR ALTER PROCEDURE etl.usp_cargar_ventas
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @id int = etl.fn_ejecucion_actual();
    IF @id IS NULL THROW 50020, 'No hay una ejecución EN CURSO: ejecutar etl.usp_iniciar_ejecucion.', 1;
    IF NOT EXISTS (SELECT 1 FROM etl.ventas_sqlserver) THROW 50022, 'El flujo de datos de SSIS no aterrizó ventas de SQL Server en etl.ventas_sqlserver.', 1;
    IF NOT EXISTS (SELECT 1 FROM [$(STG)].stg.odoo_detalles) OR NOT EXISTS (SELECT 1 FROM [$(STG)].stg.csv_ventas_historicas)
        THROW 50021, 'Staging vacío: ejecutar primero el workflow de KNIME.', 1;

    CREATE TABLE #lineas (
        sistema_origen  varchar(10)   NOT NULL,
        id_venta        varchar(20)   NULL,
        id_detalle      varchar(20)   NULL,
        id_cliente      varchar(12)   NULL,
        id_producto     varchar(12)   NULL,
        id_sucursal     varchar(12)   NULL,
        fecha           date          NULL,
        cantidad        int           NULL,
        precio_unitario decimal(12,2) NULL,
        descuento       decimal(5,4)  NULL,
        costo_unitario  decimal(12,2) NULL,
        tiene_cabecera  bit           NOT NULL,
        corregido       bit           NOT NULL
    );

    -- Odoo (staging de KNIME): detalle con su cabecera
    INSERT INTO #lineas
    SELECT 'ODOO', d.id_venta, d.id_detalle, v.id_cliente, d.id_producto, v.id_sucursal, v.fecha,
           d.cantidad, d.precio_unitario, d.descuento, d.costo_unitario, IIF(v.id_venta IS NULL, 0, 1), 0
    FROM [$(STG)].stg.odoo_detalles d
    LEFT JOIN [$(STG)].stg.odoo_ventas v ON v.id_venta = d.id_venta;

    -- SQL Server operacional (aterrizado por SSIS): homologación de textos y del tipo del descuento
    INSERT INTO #lineas
    SELECT 'SQLSERVER', LTRIM(RTRIM(s.id_venta)), LTRIM(RTRIM(s.id_detalle)), LTRIM(RTRIM(s.id_cliente)), LTRIM(RTRIM(s.id_producto)), LTRIM(RTRIM(s.id_sucursal)),
           s.fecha, s.cantidad, s.precio_unitario, CAST(s.descuento AS decimal(5,4)), s.costo_unitario,
           IIF(s.fecha IS NULL AND s.id_cliente IS NULL, 0, 1),
           IIF(DATALENGTH(s.id_venta) <> DATALENGTH(LTRIM(RTRIM(s.id_venta))) OR DATALENGTH(s.id_detalle) <> DATALENGTH(LTRIM(RTRIM(s.id_detalle)))
               OR DATALENGTH(s.id_cliente) <> DATALENGTH(LTRIM(RTRIM(s.id_cliente))) OR DATALENGTH(s.id_producto) <> DATALENGTH(LTRIM(RTRIM(s.id_producto)))
               OR DATALENGTH(s.id_sucursal) <> DATALENGTH(LTRIM(RTRIM(s.id_sucursal))), 1, 0)
    FROM etl.ventas_sqlserver s;

    -- CSV histórico (procesado por KNIME)
    INSERT INTO #lineas
    SELECT 'CSV', id_venta, id_detalle, id_cliente, id_producto, id_sucursal, fecha,
           cantidad, precio_unitario, descuento, costo_unitario, 1, 0
    FROM [$(STG)].stg.csv_ventas_historicas;

    -- Duplicados por clave de negocio y resolución de claves sustitutas
    WITH x AS (
        SELECT *, ROW_NUMBER() OVER (PARTITION BY sistema_origen, id_detalle ORDER BY (SELECT NULL)) AS rn FROM #lineas
    )
    SELECT x.sistema_origen, x.id_venta, x.id_detalle, x.cantidad, x.precio_unitario, x.descuento, x.costo_unitario, x.corregido, x.rn,
           f.sk_fecha, c.sk_cliente, p.sk_producto, s.sk_sucursal,
           CASE WHEN x.rn > 1 THEN NULL
                WHEN x.id_detalle IS NULL OR x.id_venta IS NULL THEN N'Identificador de venta o detalle vacío'
                WHEN x.tiene_cabecera = 0 THEN N'Detalle sin venta (cabecera inexistente)'
                WHEN x.cantidad IS NULL OR x.cantidad <= 0 THEN N'Cantidad no positiva'
                WHEN x.descuento IS NULL OR x.descuento < 0 OR x.descuento > 1 THEN N'Descuento fuera del rango 0 a 1'
                WHEN x.precio_unitario IS NULL OR x.precio_unitario < 0 OR x.costo_unitario IS NULL OR x.costo_unitario < 0 THEN N'Precio o costo inválido'
                WHEN c.sk_cliente IS NULL THEN N'Cliente inexistente en Dim_Cliente'
                WHEN p.sk_producto IS NULL THEN N'Producto inexistente en Dim_Producto'
                WHEN s.sk_sucursal IS NULL THEN N'Sucursal inexistente en Dim_Sucursal'
                WHEN f.sk_fecha IS NULL THEN N'Fecha fuera de Dim_Fecha' END AS motivo
    INTO #resueltas
    FROM x
    LEFT JOIN dw.Dim_Cliente  c ON c.id_cliente  = x.id_cliente  AND c.sk_cliente  > 0
    LEFT JOIN dw.Dim_Producto p ON p.id_producto = x.id_producto AND p.sk_producto > 0
    LEFT JOIN dw.Dim_Sucursal s ON s.id_sucursal = x.id_sucursal AND s.sk_sucursal > 0
    LEFT JOIN dw.Dim_Fecha    f ON f.fecha       = x.fecha;

    INSERT INTO ctl.Rechazos_DW (id_ejecucion, fuente, destino, clave_negocio, motivo)
    SELECT @id, sistema_origen, 'dw.Fact_Ventas', id_detalle, motivo FROM #resueltas WHERE motivo IS NOT NULL;

    DECLARE @upd TABLE (sistema_origen varchar(10));
    DECLARE @ins TABLE (sistema_origen varchar(10));
    BEGIN TRANSACTION;
    UPDATE f
       SET f.sk_fecha = v.sk_fecha, f.sk_cliente = v.sk_cliente, f.sk_producto = v.sk_producto, f.sk_sucursal = v.sk_sucursal,
           f.id_venta_origen = v.id_venta, f.cantidad = v.cantidad, f.precio_unitario = v.precio_unitario,
           f.descuento = v.descuento, f.costo_unitario = v.costo_unitario,
           f.id_ejecucion_carga = @id, f.fecha_actualizacion = SYSDATETIME()
    OUTPUT inserted.sistema_origen INTO @upd (sistema_origen)
    FROM dw.Fact_Ventas f
    JOIN #resueltas v ON f.sistema_origen = v.sistema_origen AND f.id_detalle_origen = v.id_detalle
    WHERE v.rn = 1 AND v.motivo IS NULL
      AND EXISTS (SELECT f.sk_fecha, f.sk_cliente, f.sk_producto, f.sk_sucursal, f.id_venta_origen, f.cantidad, f.precio_unitario, f.descuento, f.costo_unitario
                  EXCEPT
                  SELECT v.sk_fecha, v.sk_cliente, v.sk_producto, v.sk_sucursal, v.id_venta, v.cantidad, v.precio_unitario, v.descuento, v.costo_unitario);

    INSERT INTO dw.Fact_Ventas (sk_fecha, sk_cliente, sk_producto, sk_sucursal, sistema_origen, id_venta_origen, id_detalle_origen,
                                cantidad, precio_unitario, descuento, costo_unitario, id_ejecucion_carga)
    OUTPUT inserted.sistema_origen INTO @ins (sistema_origen)
    SELECT v.sk_fecha, v.sk_cliente, v.sk_producto, v.sk_sucursal, v.sistema_origen, v.id_venta, v.id_detalle,
           v.cantidad, v.precio_unitario, v.descuento, v.costo_unitario, @id
    FROM #resueltas v
    WHERE v.rn = 1 AND v.motivo IS NULL
      AND NOT EXISTS (SELECT 1 FROM dw.Fact_Ventas f WHERE f.sistema_origen = v.sistema_origen AND f.id_detalle_origen = v.id_detalle);
    COMMIT TRANSACTION;

    -- Control por fuente. Para el CSV se suman los conteos de KNIME (extracción, duplicados, correcciones y rechazos).
    WITH k AS (
        SELECT fuente, extraidos, duplicados, corregidos, rechazados
        FROM [$(STG)].stg.control_calidad
        WHERE fuente = 'ventas_historicas.csv'
          AND id_ejecucion = (SELECT TOP (1) id_ejecucion FROM [$(STG)].stg.control_calidad ORDER BY id_control DESC)
    ),
    r AS (
        SELECT sistema_origen,
               COUNT(*) AS lineas,
               SUM(IIF(rn > 1, 1, 0)) AS dup,
               SUM(IIF(rn = 1 AND motivo IS NULL AND corregido = 1, 1, 0)) AS corr,
               SUM(IIF(motivo IS NOT NULL, 1, 0)) AS rech,
               SUM(IIF(rn = 1 AND motivo IS NULL, 1, 0)) AS val
        FROM #resueltas GROUP BY sistema_origen
    ),
    i AS (SELECT sistema_origen, COUNT(*) AS n FROM @ins GROUP BY sistema_origen),
    u AS (SELECT sistema_origen, COUNT(*) AS n FROM @upd GROUP BY sistema_origen)
    INSERT INTO ctl.Control_Carga (id_ejecucion, fuente, destino, extraidos, duplicados, corregidos, rechazados, validos, insertados, actualizados, sin_cambios)
    SELECT @id, r.sistema_origen, 'dw.Fact_Ventas',
           IIF(k.fuente IS NULL, r.lineas, k.extraidos),
           r.dup + ISNULL(k.duplicados, 0),
           r.corr + ISNULL(k.corregidos, 0),
           r.rech + ISNULL(k.rechazados, 0),
           r.val,
           ISNULL(i.n, 0), ISNULL(u.n, 0), r.val - ISNULL(i.n, 0) - ISNULL(u.n, 0)
    FROM r
    LEFT JOIN k ON r.sistema_origen = 'CSV'
    LEFT JOIN i ON i.sistema_origen = r.sistema_origen
    LEFT JOIN u ON u.sistema_origen = r.sistema_origen;

    SELECT fuente, extraidos, duplicados, corregidos, rechazados, validos, insertados, actualizados, sin_cambios
    FROM ctl.Control_Carga WHERE id_ejecucion = @id AND destino = 'dw.Fact_Ventas' ORDER BY fuente;
END
GO
-- 4) Tendencias (producto-fecha) e inventario (producto-sucursal)
CREATE OR ALTER PROCEDURE etl.usp_cargar_tendencias_inventario
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @id int = etl.fn_ejecucion_actual();
    IF @id IS NULL THROW 50020, 'No hay una ejecución EN CURSO: ejecutar etl.usp_iniciar_ejecucion.', 1;
    DECLARE @acc TABLE (accion nvarchar(10));

    SELECT t.id_tendencia, t.factor_tendencia, t.justificacion, p.sk_producto, f.sk_fecha,
           CASE WHEN p.sk_producto IS NULL THEN N'Producto inexistente en Dim_Producto'
                WHEN f.sk_fecha IS NULL THEN N'Fecha fuera de Dim_Fecha'
                WHEN t.factor_tendencia < -1 OR t.factor_tendencia > 1 THEN N'Factor fuera del rango -1 a 1' END AS motivo
    INTO #tend
    FROM [$(STG)].stg.csv_tendencias t
    LEFT JOIN dw.Dim_Producto p ON p.id_producto = t.id_producto AND p.sk_producto > 0
    LEFT JOIN dw.Dim_Fecha f ON f.fecha = t.fecha;

    SELECT i.id_producto, i.id_sucursal, i.stock, p.sk_producto, s.sk_sucursal,
           CASE WHEN p.sk_producto IS NULL THEN N'Producto inexistente en Dim_Producto'
                WHEN s.sk_sucursal IS NULL THEN N'Sucursal inexistente en Dim_Sucursal'
                WHEN i.stock < 0 THEN N'Stock negativo' END AS motivo
    INTO #inv
    FROM [$(STG)].stg.odoo_inventario i
    LEFT JOIN dw.Dim_Producto p ON p.id_producto = i.id_producto AND p.sk_producto > 0
    LEFT JOIN dw.Dim_Sucursal s ON s.id_sucursal = i.id_sucursal AND s.sk_sucursal > 0;

    INSERT INTO ctl.Rechazos_DW (id_ejecucion, fuente, destino, clave_negocio, motivo)
    SELECT @id, 'CSV', 'dw.Fact_Tendencias', id_tendencia, motivo FROM #tend WHERE motivo IS NOT NULL
    UNION ALL
    SELECT @id, 'ODOO', 'dw.Fact_Inventario', CONCAT(id_producto, '-', id_sucursal), motivo FROM #inv WHERE motivo IS NOT NULL;

    BEGIN TRANSACTION;
    MERGE dw.Fact_Tendencias AS d
    USING (SELECT * FROM #tend WHERE motivo IS NULL) AS s
       ON d.id_tendencia = s.id_tendencia
    WHEN MATCHED AND (d.sk_producto <> s.sk_producto OR d.sk_fecha <> s.sk_fecha OR d.factor_tendencia <> s.factor_tendencia OR d.justificacion <> s.justificacion) THEN
        UPDATE SET d.sk_producto = s.sk_producto, d.sk_fecha = s.sk_fecha, d.factor_tendencia = s.factor_tendencia,
                   d.justificacion = s.justificacion, d.id_ejecucion_carga = @id, d.fecha_actualizacion = SYSDATETIME()
    WHEN NOT MATCHED BY TARGET THEN
        INSERT (id_tendencia, sk_producto, sk_fecha, factor_tendencia, justificacion, id_ejecucion_carga)
        VALUES (s.id_tendencia, s.sk_producto, s.sk_fecha, s.factor_tendencia, s.justificacion, @id)
    OUTPUT $action INTO @acc (accion);

    WITH k AS (
        SELECT extraidos, duplicados, corregidos, rechazados FROM [$(STG)].stg.control_calidad
        WHERE fuente = 'tendencias.csv' AND id_ejecucion = (SELECT TOP (1) id_ejecucion FROM [$(STG)].stg.control_calidad ORDER BY id_control DESC)
    )
    INSERT INTO ctl.Control_Carga (id_ejecucion, fuente, destino, extraidos, duplicados, corregidos, rechazados, validos, insertados, actualizados, sin_cambios)
    SELECT @id, 'CSV', 'dw.Fact_Tendencias',
           ISNULL(k.extraidos, t.total), ISNULL(k.duplicados, 0), ISNULL(k.corregidos, 0), ISNULL(k.rechazados, 0) + t.rech, t.val,
           a.ins, a.upd, t.val - a.ins - a.upd
    FROM (SELECT COUNT(*) AS total, SUM(IIF(motivo IS NULL, 1, 0)) AS val, SUM(IIF(motivo IS NULL, 0, 1)) AS rech FROM #tend) t
    CROSS JOIN (SELECT ISNULL(SUM(IIF(accion = 'INSERT', 1, 0)), 0) AS ins, ISNULL(SUM(IIF(accion = 'UPDATE', 1, 0)), 0) AS upd FROM @acc) a
    LEFT JOIN k ON 1 = 1;

    DELETE FROM @acc;
    MERGE dw.Fact_Inventario AS d
    USING (SELECT * FROM #inv WHERE motivo IS NULL) AS s
       ON d.sk_producto = s.sk_producto AND d.sk_sucursal = s.sk_sucursal
    WHEN MATCHED AND d.stock <> s.stock THEN
        UPDATE SET d.stock = s.stock, d.id_ejecucion_carga = @id, d.fecha_actualizacion = SYSDATETIME()
    WHEN NOT MATCHED BY TARGET THEN
        INSERT (sk_producto, sk_sucursal, stock, id_ejecucion_carga) VALUES (s.sk_producto, s.sk_sucursal, s.stock, @id)
    OUTPUT $action INTO @acc (accion);

    INSERT INTO ctl.Control_Carga (id_ejecucion, fuente, destino, extraidos, rechazados, validos, insertados, actualizados, sin_cambios)
    SELECT @id, 'ODOO', 'dw.Fact_Inventario', t.total, t.rech, t.val, a.ins, a.upd, t.val - a.ins - a.upd
    FROM (SELECT COUNT(*) AS total, SUM(IIF(motivo IS NULL, 1, 0)) AS val, SUM(IIF(motivo IS NULL, 0, 1)) AS rech FROM #inv) t
    CROSS JOIN (SELECT ISNULL(SUM(IIF(accion = 'INSERT', 1, 0)), 0) AS ins, ISNULL(SUM(IIF(accion = 'UPDATE', 1, 0)), 0) AS upd FROM @acc) a;
    COMMIT TRANSACTION;

    SELECT destino, extraidos, rechazados, validos, insertados, actualizados, sin_cambios
    FROM ctl.Control_Carga WHERE id_ejecucion = @id AND destino IN ('dw.Fact_Tendencias', 'dw.Fact_Inventario');
END
GO
-- 5) Cierra la ejecución (EXITOSA, o FALLIDA desde el manejador de errores de SSIS)
CREATE OR ALTER PROCEDURE etl.usp_finalizar_ejecucion
    @estado  varchar(12)    = 'EXITOSA',
    @mensaje nvarchar(2000) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @id int = etl.fn_ejecucion_actual();
    IF @id IS NULL RETURN;
    IF @estado = 'EXITOSA'
        SET @mensaje = CONCAT(ISNULL(@mensaje + N' | ', N''),
                              N'Fact_Ventas: ', (SELECT COUNT(*) FROM dw.Fact_Ventas), N' líneas; ',
                              N'rechazos en el DW: ', (SELECT COUNT(*) FROM ctl.Rechazos_DW WHERE id_ejecucion = @id), N'; ',
                              N'hechos con miembro desconocido: ', (SELECT COUNT(*) FROM dw.Fact_Ventas WHERE sk_cliente = -1 OR sk_producto = -1 OR sk_sucursal = -1));
    UPDATE ctl.Ejecucion_ETL SET estado = @estado, fin = SYSDATETIME(), mensaje = @mensaje WHERE id_ejecucion = @id;
    SELECT id_ejecucion, tipo_carga, estado, inicio, fin, mensaje FROM ctl.Ejecucion_ETL WHERE id_ejecucion = @id;
END
GO
-- Utilidad para demostraciones: vacía dimensiones y hechos (conserva el historial de control)
CREATE OR ALTER PROCEDURE etl.usp_reiniciar_dw
    @confirmar bit = 0
AS
BEGIN
    SET NOCOUNT ON;
    IF @confirmar = 0 THROW 50030, 'Para vaciar el DW ejecutar: EXEC etl.usp_reiniciar_dw @confirmar = 1', 1;
    DELETE FROM dw.Fact_Ventas;
    DELETE FROM dw.Fact_Tendencias;
    DELETE FROM dw.Fact_Inventario;
    DELETE FROM dw.Dim_Cliente WHERE sk_cliente > 0;
    DELETE FROM dw.Dim_Producto WHERE sk_producto > 0;
    DELETE FROM dw.Dim_Sucursal WHERE sk_sucursal > 0;
    DBCC CHECKIDENT ('dw.Fact_Ventas', RESEED, 0) WITH NO_INFOMSGS;
    DBCC CHECKIDENT ('dw.Fact_Tendencias', RESEED, 0) WITH NO_INFOMSGS;
    DBCC CHECKIDENT ('dw.Dim_Cliente', RESEED, 0) WITH NO_INFOMSGS;
    DBCC CHECKIDENT ('dw.Dim_Producto', RESEED, 0) WITH NO_INFOMSGS;
    DBCC CHECKIDENT ('dw.Dim_Sucursal', RESEED, 0) WITH NO_INFOMSGS;
    TRUNCATE TABLE etl.ventas_sqlserver;
    SELECT 'DW vaciado' AS resultado;
END
GO
PRINT 'Integración del DW (esquema etl) lista.';
