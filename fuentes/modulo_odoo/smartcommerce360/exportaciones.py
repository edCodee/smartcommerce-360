"""Exportaciones reproducibles de las fuentes externas, sin dependencias de Odoo."""
import csv
import io
import zipfile


def csv_bytes(rows):
    f = io.StringIO(newline='')
    writer = csv.DictWriter(f, fieldnames=list(rows[0]))
    writer.writeheader()
    writer.writerows(rows)
    return f.getvalue().encode('utf-8-sig')


def sql_bytes(data, postgres=False):
    schema = 'public' if postgres else 'dbo'
    header = ('-- PostgreSQL: ejecutar en una base EXTERNA nueva, no en la de Odoo.\nBEGIN;\n' if postgres else
              "-- SQL Server: ejecutar en una base operacional nueva.\nSET XACT_ABORT ON;\nIF OBJECT_ID('dbo.ventas') IS NOT NULL OR OBJECT_ID('dbo.detalle_ventas') IS NOT NULL THROW 50001, 'Usar una base nueva', 1;\nBEGIN TRANSACTION;\n")
    v, l = schema+'.ventas', schema+'.detalle_ventas'
    header += f'CREATE TABLE {v} (id_venta varchar(20) PRIMARY KEY,id_cliente varchar(12) NOT NULL,id_sucursal varchar(12) NOT NULL,fecha date NOT NULL);\n'
    header += f'CREATE TABLE {l} (id_detalle varchar(20) PRIMARY KEY,id_venta varchar(20) NOT NULL REFERENCES {v}(id_venta),id_producto varchar(12) NOT NULL,cantidad int NOT NULL CHECK(cantidad>0),precio_unitario decimal(12,2) NOT NULL,descuento decimal(5,2) NOT NULL CHECK(descuento BETWEEN 0 AND 1),costo_unitario decimal(12,2) NOT NULL);\n'
    def literal(x):
        return "'"+str(x).replace("'", "''")+"'"
    out = [header]
    for table, key in [(v,'sql_venta'),(l,'sql_detalle')]:
        rows=data[key]
        for i in range(0,len(rows),500):
            out.append('INSERT INTO '+table+' ('+','.join(rows[0])+') VALUES\n'+',\n'.join('('+','.join(literal(x) for x in row.values())+')' for row in rows[i:i+500])+';\n')
    out.append('COMMIT;\n')
    return ''.join(out).encode('utf-8' if postgres else 'utf-8-sig')


def build_exports(data):
    files={'ventas_historicas.csv':csv_bytes(data['historico']), 'tendencias.csv':csv_bytes(data['tendencias']), 'ventas_sqlserver.sql':sql_bytes(data), 'ventas_postgresql.sql':sql_bytes(data,True)}
    buf=io.BytesIO()
    with zipfile.ZipFile(buf,'w',zipfile.ZIP_DEFLATED) as z:
        for name,content in files.items(): z.writestr(name,content)
        z.writestr('LEEME.txt','Ejecutar SOLO uno de los scripts SQL en una base operacional nueva. Para el supletorio original usar SQL Server. PostgreSQL es una alternativa, no una fuente adicional. No ejecutar en la base interna de Odoo. Los CSV contienen inconsistencias intencionales. Semilla fija: 3602026.\n')
    files['fuentes_smartcommerce.zip']=buf.getvalue()
    return files
