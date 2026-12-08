from fastapi import APIRouter, Depends, Path, Query

from ..consultas import DESDE_VENTAS, METRICAS, FiltrosVentas, enriquecer, rango_fechas
from ..db import consultar
from ..errores import ErrorApi

router = APIRouter(tags=["Productos"])


@router.get("/productos/ranking", summary="Ranking de productos por ingresos o unidades (procedimiento rpt.usp_ranking_productos)")
def ranking(
    criterio: str = Query("INGRESOS", pattern="^(?i)(ingresos|unidades)$", description="INGRESOS o UNIDADES."),
    top: int = Query(10, ge=1, le=100, description="Cantidad de posiciones (1 a 100)."),
    filtros: FiltrosVentas = Depends(),
):
    desde, hasta = rango_fechas()
    inicio, fin = filtros.fecha_inicio or desde, filtros.fecha_fin or hasta
    if inicio is None:
        return {"datos": [], "criterio": criterio.upper(), "top": top, "filtros": filtros.como_dict()}
    filas = consultar("EXEC rpt.usp_ranking_productos @fecha_inicio = ?, @fecha_fin = ?, @criterio = ?, @top = ?, @id_categoria = ?, @id_sucursal = ?",
                      [inicio, fin, criterio.upper(), top, filtros.id_categoria, filtros.id_sucursal])
    return {"datos": filas, "criterio": criterio.upper(), "top": top, "filtros": filtros.como_dict(inicio, fin)}


@router.get("/productos/{id_producto}", summary="Información comercial de un producto")
def producto(id_producto: str = Path(..., max_length=12, description="Identificador, p. ej. P001."), filtros: FiltrosVentas = Depends()):
    catalogo = consultar("SELECT IdProducto AS id_producto, Producto AS nombre, IdCategoria AS id_categoria, Categoria AS categoria, "
                         "PrecioLista AS precio_lista, CostoLista AS costo_lista FROM bi.Producto WHERE IdProducto = ?", [id_producto])
    if not catalogo:
        raise ErrorApi(404, "PRODUCTO_NO_ENCONTRADO", f"No existe el producto {id_producto}.")
    w, p = filtros.where(incluir_categoria=False)
    indicadores = enriquecer(consultar(f"SELECT {METRICAS} {DESDE_VENTAS} WHERE {w} AND p.IdProducto = ?", p + [id_producto])[0])
    stock = consultar("SELECT s.IdSucursal AS id_sucursal, s.Sucursal AS sucursal, i.Stock AS stock FROM bi.Inventario i "
                      "JOIN bi.Sucursal s ON s.sk_sucursal = i.sk_sucursal JOIN bi.Producto p ON p.sk_producto = i.sk_producto "
                      "WHERE p.IdProducto = ? ORDER BY s.IdSucursal", [id_producto])
    tendencias = consultar("SELECT t.IdTendencia AS id_tendencia, f.Fecha AS fecha, t.FactorTendencia AS factor_tendencia, t.Justificacion AS justificacion "
                           "FROM bi.Tendencias t JOIN bi.Producto p ON p.sk_producto = t.sk_producto JOIN bi.Fecha f ON f.sk_fecha = t.sk_fecha "
                           "WHERE p.IdProducto = ? ORDER BY f.Fecha", [id_producto])
    return {"datos": {**catalogo[0], "indicadores": indicadores, "stock_total": sum(x["stock"] for x in stock),
                      "stock_por_sucursal": stock, "tendencias": tendencias}, "filtros": filtros.como_dict()}
