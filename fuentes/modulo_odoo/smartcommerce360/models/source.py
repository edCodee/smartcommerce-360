from odoo import models, fields

class Cliente(models.Model):
    _name = "smartcommerce.cliente"
    _description = "SmartCommerce cliente"
    _rec_name = "id_cliente"
    id_cliente = fields.Char(required=True)
    nombre = fields.Char(required=True)
    edad = fields.Integer(required=True)
    ciudad = fields.Char(required=True)
    _sql_constraints = [("unique_code", "unique(id_cliente)", "Código duplicado")]

class Venta(models.Model):
    _name = "smartcommerce.venta"
    _description = "SmartCommerce venta"
    _rec_name = "id_venta"
    id_venta = fields.Char(required=True)
    id_cliente = fields.Char(required=True)
    id_sucursal = fields.Char(required=True)
    fecha = fields.Date(required=True)
    _sql_constraints = [("unique_code", "unique(id_venta)", "Código duplicado")]

class Detalle(models.Model):
    _name = "smartcommerce.detalle"
    _description = "SmartCommerce detalle"
    _rec_name = "id_detalle"
    id_detalle = fields.Char(required=True)
    id_venta = fields.Char(required=True)
    id_producto = fields.Char(required=True)
    cantidad = fields.Integer(required=True)
    precio_unitario = fields.Float(required=True, digits=(12, 2))
    descuento = fields.Float(required=True, digits=(12, 2))
    costo_unitario = fields.Float(required=True, digits=(12, 2))
    _sql_constraints = [("unique_code", "unique(id_detalle)", "Código duplicado")]

class Categoria(models.Model):
    _name = "smartcommerce.categoria"
    _description = "SmartCommerce categoria"
    _rec_name = "id_categoria"
    id_categoria = fields.Char(required=True)
    nombre = fields.Char(required=True)
    _sql_constraints = [("unique_code", "unique(id_categoria)", "Código duplicado")]

class Producto(models.Model):
    _name = "smartcommerce.producto"
    _description = "SmartCommerce producto"
    _rec_name = "id_producto"
    id_producto = fields.Char(required=True)
    nombre = fields.Char(required=True)
    id_categoria = fields.Char(required=True)
    precio = fields.Float(required=True, digits=(12, 2))
    costo = fields.Float(required=True, digits=(12, 2))
    _sql_constraints = [("unique_code", "unique(id_producto)", "Código duplicado")]

class Sucursal(models.Model):
    _name = "smartcommerce.sucursal"
    _description = "SmartCommerce sucursal"
    _rec_name = "id_sucursal"
    id_sucursal = fields.Char(required=True)
    nombre = fields.Char(required=True)
    ciudad = fields.Char(required=True)
    _sql_constraints = [("unique_code", "unique(id_sucursal)", "Código duplicado")]

class Inventario(models.Model):
    _name = "smartcommerce.inventario"
    _description = "SmartCommerce inventario"
    _rec_name = "id_producto"
    id_producto = fields.Char(required=True)
    id_sucursal = fields.Char(required=True)
    stock = fields.Integer(required=True)
    _sql_constraints = [("unique_code", "unique(id_producto, id_sucursal)", "Código duplicado")]

