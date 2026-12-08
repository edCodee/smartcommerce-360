-- SmartCommerce 360 - Consulta del origen OLE DB del flujo de datos de SSIS (conexión: SC360_Operacional)
-- Extrae cada línea de detalle con los datos de su venta. Se usa LEFT JOIN para que un detalle sin venta
-- llegue con la cabecera vacía y el DW lo rechace con motivo, en lugar de perderse sin registro.
SELECT d.id_detalle, d.id_venta, v.id_cliente, v.id_sucursal, v.fecha,
       d.id_producto, d.cantidad, d.precio_unitario, d.descuento, d.costo_unitario
FROM dbo.detalle_ventas AS d
LEFT JOIN dbo.ventas AS v ON v.id_venta = d.id_venta
