from fastapi import APIRouter, Depends

from ..consultas import DESDE_VENTAS, METRICAS, FiltrosVentas, enriquecer
from ..db import consultar

router = APIRouter(tags=["Sucursales"])


@router.get("/sucursales", summary="Indicadores de rendimiento comercial por sucursal")
def sucursales(filtros: FiltrosVentas = Depends()):
    w, p = filtros.where(incluir_sucursal=False)
    filas = consultar(f"SELECT s.IdSucursal AS id_sucursal, s.Sucursal AS sucursal, s.Ciudad AS ciudad, {METRICAS} {DESDE_VENTAS} "
                      f"WHERE {w} GROUP BY s.IdSucursal, s.Sucursal, s.Ciudad ORDER BY ingresos_netos DESC", p)
    total = sum(x["ingresos_netos"] for x in filas)
    for posicion, fila in enumerate(filas, start=1):
        enriquecer(fila)
        fila["posicion"] = posicion
        fila["participacion_pct"] = round(100.0 * fila["ingresos_netos"] / total, 2) if total else 0.0
    return {"datos": filas, "filtros": filtros.como_dict()}
