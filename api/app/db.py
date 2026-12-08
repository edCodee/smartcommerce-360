"""Acceso al Data Warehouse con pyodbc. Todas las consultas usan parámetros (?), nunca concatenación de valores."""
import re
from datetime import date, datetime
from decimal import Decimal

import pyodbc

from .config import CONFIG
from .errores import ErrorApi


def _cadena() -> str:
    if CONFIG.usuario and CONFIG.clave:
        autenticacion = f"UID={CONFIG.usuario};PWD={{{CONFIG.clave}}};"
    else:
        autenticacion = "Trusted_Connection=yes;"
    return (f"Driver={{{CONFIG.driver}}};Server={CONFIG.servidor};Database={CONFIG.base};"
            f"{autenticacion}Encrypt=yes;TrustServerCertificate=yes;")


def _valor(v):
    if isinstance(v, Decimal):
        return float(v)
    if isinstance(v, (datetime, date)):
        return v.isoformat()
    return v


def _traducir(e: pyodbc.Error) -> ErrorApi:
    texto = str(e)
    estado_sql = str(e.args[0]) if e.args else ""
    validacion = re.search(r"\]([^\]]*?)\s*\((5\d{4})\)", texto)
    if validacion:
        return ErrorApi(400, "PARAMETRO_INVALIDO", validacion.group(1).strip(), {"codigo_sql": int(validacion.group(2))})
    if estado_sql.startswith("08") or estado_sql in ("28000", "HYT00"):
        return ErrorApi(503, "BASE_DATOS_NO_DISPONIBLE", "No se pudo conectar con el Data Warehouse.")
    return ErrorApi(500, "ERROR_BASE_DATOS", "Error al consultar el Data Warehouse.")


def consultar(sql: str, parametros=()) -> list[dict]:
    try:
        cn = pyodbc.connect(_cadena(), timeout=10, autocommit=True)
    except pyodbc.Error as e:
        raise ErrorApi(503, "BASE_DATOS_NO_DISPONIBLE", "No se pudo conectar con el Data Warehouse.") from e
    try:
        cur = cn.cursor()
        if parametros:
            cur.execute(sql, *parametros)
        else:
            cur.execute(sql)
        if cur.description is None:
            return []
        columnas = [c[0] for c in cur.description]
        return [{c: _valor(v) for c, v in zip(columnas, fila)} for fila in cur.fetchall()]
    except pyodbc.Error as e:
        raise _traducir(e) from e
    finally:
        cn.close()
