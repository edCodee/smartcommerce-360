"""Tratamiento de errores: todas las respuestas de error tienen la forma
{"error": {"estado": int, "codigo": str, "mensaje": str, "detalle": any}}."""
from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from starlette.exceptions import HTTPException as StarletteHTTPException


class ErrorApi(Exception):
    def __init__(self, estado: int, codigo: str, mensaje: str, detalle=None):
        super().__init__(mensaje)
        self.estado, self.codigo, self.mensaje, self.detalle = estado, codigo, mensaje, detalle


def respuesta_error(estado: int, codigo: str, mensaje: str, detalle=None) -> JSONResponse:
    return JSONResponse(status_code=estado, content={"error": {"estado": estado, "codigo": codigo, "mensaje": mensaje, "detalle": detalle}})


def registrar_manejadores(app: FastAPI) -> None:
    @app.exception_handler(ErrorApi)
    async def _error_api(_: Request, exc: ErrorApi):
        return respuesta_error(exc.estado, exc.codigo, exc.mensaje, exc.detalle)

    @app.exception_handler(RequestValidationError)
    async def _validacion(_: Request, exc: RequestValidationError):
        detalle = [{"campo": ".".join(str(p) for p in e.get("loc", []) if p not in ("query", "path")), "mensaje": e.get("msg", "")}
                   for e in exc.errors()]
        return respuesta_error(400, "PARAMETRO_INVALIDO", "Uno o más parámetros no son válidos.", detalle)

    @app.exception_handler(StarletteHTTPException)
    async def _http(_: Request, exc: StarletteHTTPException):
        if exc.status_code == 404:
            return respuesta_error(404, "RECURSO_NO_ENCONTRADO", "La ruta solicitada no existe.")
        if exc.status_code == 405:
            return respuesta_error(405, "METODO_NO_PERMITIDO", "Método HTTP no permitido para esta ruta.")
        return respuesta_error(exc.status_code, "ERROR_HTTP", str(exc.detail))

    @app.exception_handler(Exception)
    async def _general(_: Request, __: Exception):
        return respuesta_error(500, "ERROR_INTERNO", "Error interno del servidor.")
