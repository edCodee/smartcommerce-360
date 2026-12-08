from fastapi import APIRouter, Depends

from ..consultas import DESDE_VENTAS, METRICAS, FiltrosVentas, enriquecer
from ..db import consultar

router = APIRouter(tags=["Indicadores"])


@router.get("/indicadores", summary="Indicadores comerciales: ingresos, unidades, clientes, margen y ventas")
def indicadores(filtros: FiltrosVentas = Depends()):
    w, p = filtros.where()
    fila = consultar(f"SELECT {METRICAS} {DESDE_VENTAS} WHERE {w}", p)[0]
    return {"datos": enriquecer(fila), "filtros": filtros.como_dict()}


@router.get("/indicadores/mensual", summary="Evolución mensual de los indicadores")
def mensual(filtros: FiltrosVentas = Depends()):
    w, p = filtros.where()
    filas = consultar(f"SELECT f.[AñoMes] AS anio_mes, f.EtiquetaMes AS mes, {METRICAS} {DESDE_VENTAS} WHERE {w} "
                      "GROUP BY f.[AñoMes], f.EtiquetaMes ORDER BY f.[AñoMes]", p)
    return {"datos": [enriquecer(x) for x in filas], "filtros": filtros.como_dict()}
