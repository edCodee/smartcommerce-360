"""SmartCommerce 360 - API REST.
Consulta información real del Data Warehouse (vistas bi, procedimientos rpt) y de la segmentación K-Means (esquema ml).
Documentación interactiva en /docs (OpenAPI en /openapi.json)."""
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from . import VERSION
from .config import CONFIG
from .errores import registrar_manejadores
from .rutas import catalogos, clusters, indicadores, productos, salud, segmentacion, sucursales

app = FastAPI(
    title="SmartCommerce 360 API",
    version=VERSION,
    description="Indicadores comerciales, productos, sucursales, clústeres y segmentación de clientes del Data Warehouse SmartCommerce 360. "
                "Errores con formato {\"error\": {\"estado\", \"codigo\", \"mensaje\", \"detalle\"}}.",
)
app.add_middleware(CORSMiddleware, allow_origins=CONFIG.cors, allow_methods=["GET"], allow_headers=["*"])
registrar_manejadores(app)
for modulo in (salud, catalogos, indicadores, productos, sucursales, clusters, segmentacion):
    app.include_router(modulo.router, prefix="/api/v1")


@app.get("/", include_in_schema=False)
def inicio():
    return {"nombre": "SmartCommerce 360 API", "version": VERSION, "documentacion": "/docs", "openapi": "/openapi.json", "base": "/api/v1"}
