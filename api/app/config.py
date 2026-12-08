"""Configuración: variables de entorno del sistema o, en su defecto, el archivo .env de la raíz del proyecto.
El código no contiene credenciales."""
import os
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[2]


def _leer_env(ruta: Path) -> dict:
    valores = {}
    if ruta.exists():
        for linea in ruta.read_text(encoding="utf-8").splitlines():
            linea = linea.strip()
            if linea and not linea.startswith("#") and "=" in linea:
                clave, valor = linea.split("=", 1)
                valores[clave.strip()] = valor.strip()
    return valores


_ENV = _leer_env(RAIZ / ".env")


def _valor(clave: str, defecto: str | None = None) -> str | None:
    return os.environ.get(clave) or _ENV.get(clave) or defecto


class Config:
    servidor = _valor("SQL_SERVER", "localhost")
    base = _valor("SQL_DB_DW", "SC360_DW")
    driver = _valor("SQL_DRIVER", "ODBC Driver 18 for SQL Server")
    usuario = _valor("SQL_API_USER")
    clave = _valor("SQL_API_PASSWORD")
    host = _valor("API_HOST", "0.0.0.0")
    puerto = int(_valor("API_PORT", "8000"))
    cors = [o.strip() for o in (_valor("API_CORS_ORIGINS", "*") or "*").split(",") if o.strip()]


CONFIG = Config()
