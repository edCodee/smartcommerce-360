from typing import Optional

from fastapi import APIRouter, Path, Query

from ..db import consultar
from .clusters import modelo_vigente

router = APIRouter(tags=["Segmentación"])
COLUMNAS = "id_cliente, cliente, edad, ciudad, gasto_total, frecuencia, ticket_promedio, cluster, segmento, distancia_centro"


@router.get("/segmentacion", summary="Clientes segmentados con su clúster (paginado)")
def segmentacion(
    cluster: Optional[int] = Query(None, ge=1, le=20, description="Filtra por clúster."),
    ciudad: Optional[str] = Query(None, max_length=50, description="Filtra por ciudad del cliente."),
    buscar: Optional[str] = Query(None, max_length=50, description="Texto contenido en el nombre o el identificador."),
    pagina: int = Query(1, ge=1, description="Página, desde 1."),
    tamano: int = Query(50, ge=1, le=200, description="Registros por página (1 a 200)."),
):
    modelo = modelo_vigente()
    partes, parametros = ["1 = 1"], []
    if cluster is not None:
        partes.append("cluster = ?"); parametros.append(cluster)
    if ciudad:
        partes.append("ciudad = ?"); parametros.append(ciudad)
    if buscar:
        partes.append("(cliente LIKE ? OR id_cliente LIKE ?)"); parametros += [f"%{buscar}%", f"%{buscar}%"]
    w = " AND ".join(partes)
    total = consultar(f"SELECT COUNT(*) AS total FROM ml.vw_segmentacion_vigente WHERE {w}", parametros)[0]["total"]
    filas = consultar(f"SELECT {COLUMNAS} FROM ml.vw_segmentacion_vigente WHERE {w} ORDER BY gasto_total DESC, id_cliente "
                      "OFFSET ? ROWS FETCH NEXT ? ROWS ONLY", parametros + [(pagina - 1) * tamano, tamano])
    return {"datos": filas, "paginacion": {"pagina": pagina, "tamano": tamano, "total": total, "paginas": (total + tamano - 1) // tamano},
            "modelo": modelo["id_modelo"]}


@router.get("/segmentacion/{id_cliente}", summary="Clúster asignado a un cliente")
def cliente(id_cliente: str = Path(..., max_length=12, description="Identificador, p. ej. C0001.")):
    modelo = modelo_vigente()
    fila = consultar(f"SELECT {COLUMNAS} FROM ml.vw_segmentacion_vigente WHERE id_cliente = ?", [id_cliente])
    if not fila:
        from ..errores import ErrorApi
        raise ErrorApi(404, "CLIENTE_NO_SEGMENTADO", f"El cliente {id_cliente} no existe o no tiene compras segmentadas.")
    return {"datos": fila[0], "modelo": modelo["id_modelo"]}
