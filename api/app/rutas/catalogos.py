from fastapi import APIRouter

from ..consultas import rango_fechas
from ..db import consultar

router = APIRouter(tags=["Catálogos"])


@router.get("/catalogos", summary="Valores para filtros: sucursales, categorías, ciudades, rango de fechas y clústeres")
def catalogos():
    desde, hasta = rango_fechas()
    return {"datos": {
        "sucursales": consultar("SELECT IdSucursal AS id_sucursal, Sucursal AS nombre, Ciudad AS ciudad FROM bi.Sucursal ORDER BY IdSucursal"),
        "categorias": consultar("SELECT DISTINCT IdCategoria AS id_categoria, Categoria AS nombre FROM bi.Producto ORDER BY IdCategoria"),
        "ciudades": [f["ciudad"] for f in consultar("SELECT DISTINCT Ciudad AS ciudad FROM bi.Cliente ORDER BY Ciudad")],
        "rango_fechas": {"desde": desde.isoformat() if desde else None, "hasta": hasta.isoformat() if hasta else None},
        "clusters": consultar("SELECT cluster, segmento FROM ml.vw_clusters_vigentes ORDER BY cluster"),
    }}
