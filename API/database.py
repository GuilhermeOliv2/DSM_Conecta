import logging
import os

import psycopg
from fastapi import HTTPException, status
from psycopg.rows import dict_row

logger = logging.getLogger(__name__)


def get_connection() -> psycopg.Connection:
    required_settings = {
        "POSTGRES_DB": os.getenv("POSTGRES_DB", ""),
        "POSTGRES_PASSWORD": os.getenv("POSTGRES_PASSWORD", ""),
        "POSTGRES_USER": os.getenv("POSTGRES_USER", ""),
    }
    if any(not value for value in required_settings.values()):
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Configuração do PostgreSQL incompleta.",
        )

    try:
        return psycopg.connect(
            host=os.getenv("POSTGRES_HOST", "127.0.0.1"),
            port=int(os.getenv("POSTGRES_PORT", "5432")),
            dbname=required_settings["POSTGRES_DB"],
            user=required_settings["POSTGRES_USER"],
            password=required_settings["POSTGRES_PASSWORD"],
            row_factory=dict_row,
        )
    except (psycopg.OperationalError, ValueError) as error:
        logger.error("Não foi possível conectar ao PostgreSQL: %s", error)
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Banco de dados indisponível ou configuração inválida.",
        ) from error
