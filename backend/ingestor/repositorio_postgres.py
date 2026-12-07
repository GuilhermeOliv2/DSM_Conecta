import asyncio
import json
import os
from datetime import datetime

from ingestor.validador_mensagens import CAMPOS_LOCALIZACAO, exige_localizacao

SQL_INSERIR_EVENTO = """
INSERT INTO telemetry_event (
    event_id, session_id, category, origin, topic,
    schema_version, occurred_at, payload,
    location_latitude, location_longitude, location_accuracy
)
VALUES ($1, $2, $3, $4, $5, $6, $7, $8::jsonb, $9, $10, $11)
ON CONFLICT (event_id, occurred_at) DO NOTHING
RETURNING event_id
"""

SQL_LISTAR_DESDE = """
SELECT event_id, session_id, category, origin, occurred_at, payload
FROM telemetry_event
WHERE occurred_at >= $1
ORDER BY occurred_at
"""

SQL_LISTAR_CONTEUDO = """
SELECT id::text AS id, title, description, category, image_url
FROM app_content
WHERE is_published = TRUE
ORDER BY created_at DESC
"""


def _localizacao(evento):
    if not exige_localizacao(evento):
        return (None, None, None)
    return tuple(float(evento["payload"][campo]) for campo in CAMPOS_LOCALIZACAO)


def evento_para_linha(evento, topico):
    return (
        evento["event_id"],
        evento["session_id"],
        evento["category"],
        evento["origin"],
        topico,
        evento["schema_version"],
        datetime.fromisoformat(evento["timestamp"].replace("Z", "+00:00")),
        json.dumps(evento["payload"]),
        *_localizacao(evento),
    )


class RepositorioPostgres:
    def __init__(self, pool=None):
        self._pool = pool
        self._pool_proprio = pool is None
        self._pool_lock = asyncio.Lock()

    async def _obter_pool(self):
        if self._pool is not None:
            return self._pool
        async with self._pool_lock:
            if self._pool is None:
                import asyncpg

                self._pool = await asyncpg.create_pool(
                    user=os.environ["POSTGRES_USER"],
                    password=os.environ["POSTGRES_PASSWORD"],
                    database=os.environ["POSTGRES_DB"],
                    host=os.getenv("POSTGRES_HOST", "127.0.0.1"),
                    port=int(os.getenv("POSTGRES_PORT", "5432")),
                )
        return self._pool

    async def salvar(self, evento, topico):
        linha = evento_para_linha(evento, topico)
        pool = await self._obter_pool()
        inserido = await pool.fetchval(SQL_INSERIR_EVENTO, *linha)
        return inserido is not None

    async def listar_desde(self, instante):
        pool = await self._obter_pool()
        linhas = await pool.fetch(SQL_LISTAR_DESDE, instante)
        return [
            {
                "event_id": linha["event_id"],
                "session_id": linha["session_id"],
                "category": linha["category"],
                "origin": linha["origin"],
                "timestamp": linha["occurred_at"],
                "payload": (
                    json.loads(linha["payload"])
                    if isinstance(linha["payload"], str)
                    else linha["payload"]
                ),
            }
            for linha in linhas
        ]

    async def listar_conteudo(self):
        pool = await self._obter_pool()
        linhas = await pool.fetch(SQL_LISTAR_CONTEUDO)
        return [dict(linha) for linha in linhas]

    async def fechar(self):
        if self._pool_proprio and self._pool is not None:
            await self._pool.close()
            self._pool = None
