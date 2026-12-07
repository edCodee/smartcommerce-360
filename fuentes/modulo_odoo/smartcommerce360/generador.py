"""Generador determinista de datos sintéticos; sin dependencias externas."""
import random
from datetime import date, timedelta
from decimal import Decimal, ROUND_HALF_UP
SEED = 3602026

def money(x):
    return str(Decimal(x).quantize(Decimal('0.01'), rounding=ROUND_HALF_UP))

def generate():
    r = random.Random(SEED)
    cities = ['AMBATO','QUITO','RIOBAMBA','LATACUNGA']
    cats = ['Computación','Telefonía','Audio','Hogar','Deportes','Moda','Oficina','Gaming','Accesorios','Electrodomésticos']
    d = {}
    d['categoria'] = [dict(id_categoria=f'CAT{i:02}',nombre=n) for i,n in enumerate(cats,1)]
    d['sucursal'] = [dict(id_sucursal=f'S{i:02}',nombre='Sucursal '+c.title(),ciudad=c) for i,c in enumerate(cities,1)]
    d['cliente'] = [dict(id_cliente=f'C{i:04}',nombre=f'Cliente sintético {i:04}',edad=r.randint(18,80),ciudad=r.choice(cities)) for i in range(1,501)]
    d['producto'] = []
    for i in range(1,101):
        cat=(i-1)//10; price=Decimal(r.randint(1000,150000))/100
        d['producto'].append(dict(id_producto=f'P{i:03}',nombre=f'{cats[cat]} {i:03}',id_categoria=f'CAT{cat+1:02}',precio=money(price),costo=money(price*Decimal('0.65'))))
    d['inventario'] = [dict(id_producto=p['id_producto'],id_sucursal=s['id_sucursal'],stock=r.randint(0,250)) for p in d['producto'] for s in d['sucursal']]
    def sales(prefix,n,lines):
        v=[]; det=[]
        for i in range(1,n+1):
            v.append(dict(id_venta=f'{prefix}V{i:06}',id_cliente=f'C{((i-1)%500)+1:04}' if i<=500 else r.choice(d['cliente'])['id_cliente'],id_sucursal=r.choice(d['sucursal'])['id_sucursal'],fecha=str(date(2025,12,1)+timedelta(days=r.randrange(365)))))
            for p in r.sample(d['producto'],lines):
                det.append(dict(id_detalle=f'{prefix}D{len(det)+1:07}',id_venta=v[-1]['id_venta'],id_producto=p['id_producto'],cantidad=r.randint(1,5),precio_unitario=p['precio'],descuento=r.choice(['0.00','0.05','0.10','0.15']),costo_unitario=p['costo']))
        return v,det
    d['venta'],d['detalle']=sales('O',3000,3)
    d['sql_venta'],d['sql_detalle']=sales('S',2000,3)
    hv,hd=sales('H',4900,1); hist=[{**v,**l} for v,l in zip(hv,hd)]
    # Rangos disjuntos: 250 rechazos, 400 correcciones, 100 duplicados.
    for i,x in enumerate(hist):
        if i<75: x['fecha']='2026-02-31'
        elif i<150: x['cantidad']=-2
        elif i<200: x['id_producto']='P999'
        elif i<250: x['descuento']='1.50'
        elif i<650: x['id_producto']=' '+x['id_producto']+' '
    hist += [dict(x) for x in hist[650:750]]
    d['historico']=hist
    t=[dict(id_tendencia=f'T{i:03}',id_producto=r.choice(d['producto'])['id_producto'],fecha=str(date(2026,9,1)+timedelta(days=i%30)),factor_tendencia=r.choice(['0.15','0.25','-0.10','-0.20']),justificacion='Tendencia comercial sintética') for i in range(1,49)]
    for i,x in enumerate(t):
        if i<2: x['id_producto']='P999'
        elif i<4: x['factor_tendencia']='1.50'
        elif i<6: x['justificacion']=''
        elif i<8: x['id_producto']=' '+x['id_producto']+' '
    t += [dict(x) for x in t[8:10]]; d['tendencias']=t
    return d
