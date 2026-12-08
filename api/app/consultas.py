"""Fragmentos SQL y filtros compartidos por los servicios de ventas."""
from datetime import date
from typing import Optional

from fastapi import Query

from .db import consultar
from .errores import ErrorApi

DESDE_VENTAS = ("FROM bi.Ventas v JOIN bi.Fecha f ON f.sk_fecha = v.sk_fecha "
                "JOIN bi.Producto p ON p.sk_producto = v.sk_producto "
                "JOIN bi.Sucursal s ON s.sk_sucursal = v.sk_sucursal")
METRICAS = ("CAST(ISNULL(SUM(v.TotalNeto), 0) AS decimal(18,2)) AS ingresos_netos, "
            "ISNULL(SUM(v.Cantidad), 0) AS unidades_vendidas, "
            "COUNT(DISTINCT v.sk_cliente) AS clientes_con_compras, "
            "CAST(ISNULL(SUM(v.MargenComercial), 0) AS decimal(18,2)) AS margen_comercial, "
            "COUNT(DISTINCT v.IdVenta) AS cantidad_ventas")


def enriquecer(fila: dict) -> dict:
    ingresos = fila.get("ingresos_netos") or 0
    ventas = fila.get("cantidad_ventas") or 0
    fila["margen_pct"] = round(100.0 * (fila.get("margen_comercial") or 0) / ingresos, 2) if ingresos else 0.0
    fila["ticket_promedio"] = round(ingresos / ventas, 2) if ventas else 0.0
    return fila


def rango_fechas() -> tuple[Optional[date], Optional[date]]:
    fila = consultar("SELECT MIN(f.Fecha) AS desde, MAX(f.Fecha) AS hasta FROM bi.Ventas v JOIN bi.Fecha f ON f.sk_fecha = v.sk_fecha")[0]
    return (date.fromisoformat(fila["desde"][:10]) if fila["desde"] else None,
            date.fromisoformat(fila["hasta"][:10]) if fila["hasta"] else None)


class FiltrosVentas:
    def __init__(
        self,
        fecha_inicio: Optional[date] = Query(None, description="Fecha inicial AAAA-MM-DD (inclusive)."),
        fecha_fin: Optional[date] = Query(None, description="Fecha final AAAA-MM-DD (inclusive)."),
        id_sucursal: Optional[str] = Query(None, max_length=12, description="Sucursal, p. ej. S01."),
        id_categoria: Optional[str] = Query(None, max_length=12, description="Categoría, p. ej. CAT01."),
    ):
        if fecha_inicio and fecha_fin and fecha_inicio > fecha_fin:
            raise ErrorApi(400, "RANGO_FECHAS_INVALIDO", "fecha_inicio no puede ser mayor que fecha_fin.")
        self.fecha_inicio, self.fecha_fin = fecha_inicio, fecha_fin
        self.id_sucursal, self.id_categoria = id_sucursal, id_categoria

    def where(self, incluir_sucursal: bool = True, incluir_categoria: bool = True) -> tuple[str, list]:
        partes, parametros = ["1 = 1"], []
        if self.fecha_inicio:
            partes.append("f.Fecha >= ?"); parametros.append(self.fecha_inicio)
        if self.fecha_fin:
            partes.append("f.Fecha <= ?"); parametros.append(self.fecha_fin)
        if incluir_sucursal and self.id_sucursal:
            partes.append("s.IdSucursal = ?"); parametros.append(self.id_sucursal)
        if incluir_categoria and self.id_categoria:
            partes.append("p.IdCategoria = ?"); parametros.append(self.id_categoria)
        return " AND ".join(partes), parametros

    def como_dict(self, inicio: Optional[date] = None, fin: Optional[date] = None) -> dict:
        ini, fi = inicio or self.fecha_inicio, fin or self.fecha_fin
        return {"fecha_inicio": ini.isoformat() if ini else None, "fecha_fin": fi.isoformat() if fi else None,
                "id_sucursal": self.id_sucursal, "id_categoria": self.id_categoria}
