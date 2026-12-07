import base64
from odoo import api, fields, models
from odoo.exceptions import AccessError, UserError
from ..generador import generate, SEED
from ..exportaciones import build_exports


class SmartCommerceGenerator(models.TransientModel):
    _name = 'smartcommerce.generator'
    _description = 'Generador de datos SmartCommerce 360'

    seed = fields.Integer(default=SEED, readonly=True)
    status = fields.Text(readonly=True, default='Presione Autogenerar datos para crear los registros y los archivos.')
    generated = fields.Boolean(readonly=True)
    historical_file = fields.Binary(readonly=True, attachment=False)
    historical_name = fields.Char(default='ventas_historicas.csv', readonly=True)
    trends_file = fields.Binary(readonly=True, attachment=False)
    trends_name = fields.Char(default='tendencias.csv', readonly=True)
    sql_file = fields.Binary(readonly=True, attachment=False)
    sql_name = fields.Char(default='ventas_sqlserver.sql', readonly=True)
    pg_file = fields.Binary(readonly=True, attachment=False)
    pg_name = fields.Char(default='ventas_postgresql.sql', readonly=True)
    zip_file = fields.Binary(readonly=True, attachment=False)
    zip_name = fields.Char(default='fuentes_smartcommerce.zip', readonly=True)

    def action_generate(self):
        self.ensure_one()
        if not self.env.user.has_group('base.group_system'):
            raise AccessError('Solo administradores pueden generar los datos.')
        self.env.cr.execute('SELECT pg_advisory_xact_lock(%s)', (3602026,))
        data = generate()
        keys = {'categoria':('id_categoria',), 'producto':('id_producto',), 'sucursal':('id_sucursal',), 'inventario':('id_producto','id_sucursal'), 'cliente':('id_cliente',), 'venta':('id_venta',), 'detalle':('id_detalle',)}
        created = 0
        for name, key in keys.items():
            model = self.env['smartcommerce.'+name].sudo()
            existing = {tuple(rec[k] for k in key):rec for rec in model.search([])}
            pending = []
            for raw in data[name]:
                row = {k: float(v) if model._fields[k].type == 'float' else v for k,v in raw.items()}
                code = tuple(row[k] for k in key)
                rec = existing.pop(code, None)
                if rec:
                    changes = {k:v for k,v in row.items() if (str(rec[k]) if model._fields[k].type == 'date' else rec[k]) != v}
                    if changes:
                        raise UserError('Existen datos modificados en %s (%s). Use una base de laboratorio limpia para conservar los resultados de referencia.' % (name, code))
                else:
                    pending.append(row)
            if existing:
                raise UserError('Existen registros adicionales en %s. No se eliminarán automáticamente.' % name)
            for i in range(0,len(pending),500):
                model.create(pending[i:i+500])
            created += len(pending)
        files = build_exports(data)
        mapping = {'historical_file':'ventas_historicas.csv','trends_file':'tendencias.csv','sql_file':'ventas_sqlserver.sql','pg_file':'ventas_postgresql.sql','zip_file':'fuentes_smartcommerce.zip'}
        self.write({**{k:base64.b64encode(files[v]) for k,v in mapping.items()}, 'generated':True, 'status': 'Generación completada. Registros nuevos en Odoo: %s. Total: 13.014. Archivos disponibles para descargar.' % created})
        return {'type':'ir.actions.act_window','name':'Generador de datos','res_model':self._name,'res_id':self.id,'view_mode':'form','target':'current'}
