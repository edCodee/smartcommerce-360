from fastapi import APIRouter

from .. import VERSION
from ..db import consultar

router = APIRouter(tags=["Salud"])


@router.get("/salud", summary="Estado de la API y del Data Warehouse")
def salud():
    fila = consultar("SELECT (SELECT COUNT(*) FROM bi.Ventas) AS lineas_venta, (SELECT TOP (1) id_modelo FROM ml.vw_modelo_vigente) AS modelo_vigente")[0]
    return {"estado": "ok", "version": VERSION, "base_datos": "disponible", "lineas_venta": fila["lineas_venta"], "modelo_vigente": fila["modelo_vigente"]}
