"""Punto de entrada de la API: lee host y puerto de .env (API_HOST, API_PORT) y levanta uvicorn."""
import uvicorn

from app.config import CONFIG

if __name__ == "__main__":
    uvicorn.run("app.main:app", host=CONFIG.host, port=CONFIG.puerto, log_level="info")
