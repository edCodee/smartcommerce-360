import json
from odoo import http
from odoo.http import request

FIELDS = {'cliente': ['id_cliente', 'nombre', 'edad', 'ciudad'], 'venta': ['id_venta', 'id_cliente', 'id_sucursal', 'fecha'], 'detalle': ['id_detalle', 'id_venta', 'id_producto', 'cantidad', 'precio_unitario', 'descuento', 'costo_unitario']}
ROUTES = {'clientes':'cliente','ventas':'venta','detalles':'detalle'}
FIELDS.update({'categoria': ['id_categoria', 'nombre'], 'producto': ['id_producto', 'nombre', 'id_categoria', 'precio', 'costo'], 'sucursal': ['id_sucursal', 'nombre', 'ciudad'], 'inventario': ['id_producto', 'id_sucursal', 'stock']})
ROUTES.update({'categorias': 'categoria', 'productos': 'producto', 'sucursales': 'sucursal', 'inventario': 'inventario'})

class SmartCommerceAPI(http.Controller):
    @http.route('/smartcommerce/api/<string:entity>', type='http', auth='user', methods=['GET'], csrf=False)
    def read_source(self, entity, offset='0', limit='1000', **kw):
        def response(data, status=200):
            return request.make_response(json.dumps(data, ensure_ascii=False, default=str), headers=[('Content-Type','application/json; charset=utf-8')], status=status)
        if entity not in ROUTES:
            return response({'error':'Entidad desconocida'},404)
        try:
            offset, limit = int(offset), int(limit)
            if offset < 0 or not 1 <= limit <= 2000: raise ValueError()
        except ValueError:
            return response({'error':'offset >= 0; limit entre 1 y 2000'},400)
        name = ROUTES[entity]
        model = request.env['smartcommerce.' + name]
        data = model.search_read([], FIELDS[name], offset=offset, limit=limit, order='id asc')
        for row in data: row.pop('id', None)
        return response({'total':model.search_count([]),'offset':offset,'limit':limit,'data':data})
