from fastapi import APIRouter, Path

from ..db import consultar
from ..errores import ErrorApi

router = APIRouter(tags=["Clústeres"])
COLUMNAS = ("cluster, segmento, clientes, porcentaje_clientes, gasto_promedio, frecuencia_promedio, edad_promedio, ticket_promedio, "
            "porcentaje_ingresos, categoria_principal, centro_edad, centro_gasto, centro_frecuencia, centro_z_edad, centro_z_gasto, "
            "centro_z_frecuencia, interpretacion, recomendacion")


def modelo_vigente() -> dict:
    modelo = consultar("SELECT id_modelo, fecha, algoritmo, k, semilla, variables, estandarizacion, n_clientes, silhouette, inercia FROM ml.vw_modelo_vigente")
    if not modelo:
        raise ErrorApi(404, "MODELO_NO_DISPONIBLE", "No hay un modelo de segmentación vigente (ejecutar scripts/12_kmeans.ps1).")
    return modelo[0]


@router.get("/clusters", summary="Resumen de los clústeres del modelo K-Means vigente")
def clusters():
    return {"modelo": modelo_vigente(), "datos": consultar(f"SELECT {COLUMNAS} FROM ml.vw_clusters_vigentes ORDER BY cluster")}


@router.get("/clusters/{cluster}", summary="Detalle de un clúster con sus clientes más representativos")
def cluster(cluster: int = Path(..., ge=1, le=20, description="Número de clúster.")):
    modelo = modelo_vigente()
    fila = consultar(f"SELECT {COLUMNAS} FROM ml.vw_clusters_vigentes WHERE cluster = ?", [cluster])
    if not fila:
        raise ErrorApi(404, "CLUSTER_NO_ENCONTRADO", f"El modelo vigente no tiene el clúster {cluster}.")
    representativos = consultar("SELECT TOP (5) id_cliente, cliente, edad, ciudad, gasto_total, frecuencia, distancia_centro "
                                "FROM ml.vw_segmentacion_vigente WHERE cluster = ? ORDER BY distancia_centro", [cluster])
    return {"modelo": modelo, "datos": {**fila[0], "clientes_representativos": representativos}}
