import asyncio
import json
import os


class RepositorioPostgres:
    _pool = None

    async def salvar(self, evento):
        return await asyncio.to_thread(self._salvar, evento)

    async def listar_desde(self, instante):
        return await asyncio.to_thread(self._listar_desde, instante)

    @staticmethod
    def _conectar():
        if RepositorioPostgres._pool is None:
            from psycopg2 import pool

            configuracao = RepositorioPostgres._configuracao()
            RepositorioPostgres._pool = pool.ThreadedConnectionPool(
                minconn=1,
                maxconn=30,
                **configuracao,
            )
        return RepositorioPostgres._pool

    @staticmethod
    def _configuracao():
        return {
            "dbname": os.environ["POSTGRES_DB"],
            "user": os.environ["POSTGRES_USER"],
            "password": os.environ["POSTGRES_PASSWORD"],
            "host": os.getenv("POSTGRES_HOST", "127.0.0.1"),
            "port": os.getenv("POSTGRES_PORT", "5432"),
        }

    @classmethod
    def _obter_conexao(cls):
        pool_ = cls._conectar()
        return pool_.getconn(), pool_

    @staticmethod
    def _devolver_conexao(pool_, conexao):
        if conexao.closed:
            pool_.putconn(conexao, close=True)
            return
        conexao.commit()
        pool_.putconn(conexao)

    @classmethod
    def _salvar(cls, evento):
        conexao, pool_ = cls._obter_conexao()
        try:
            with conexao.cursor() as cursor:
                cursor.execute(
                    """
                    INSERT INTO eventos_telemetria (
                        event_id, session_id, category, origin,
                        event_timestamp, schema_version, payload
                    ) VALUES (%s, %s, %s, %s, %s, %s, %s::jsonb)
                    ON CONFLICT (event_id) DO NOTHING
                    """,
                    (
                        evento["event_id"],
                        evento["session_id"],
                        evento["category"],
                        evento["origin"],
                        evento["timestamp"],
                        evento["schema_version"],
                        json.dumps(evento["payload"]),
                    ),
                )
                return cursor.rowcount == 1
        finally:
            cls._devolver_conexao(pool_, conexao)

    @classmethod
    def _listar_desde(cls, instante):
        conexao, pool_ = cls._obter_conexao()
        try:
            with conexao.cursor() as cursor:
                cursor.execute(
                    """
                    SELECT event_id, session_id, category, origin,
                           event_timestamp, payload
                    FROM eventos_telemetria
                    WHERE event_timestamp >= %s
                    ORDER BY event_timestamp
                    """,
                    (instante,),
                )
                linhas = cursor.fetchall()
                return [
                    {
                        "event_id": linha[0],
                        "session_id": linha[1],
                        "category": linha[2],
                        "origin": linha[3],
                        "timestamp": linha[4],
                        "payload": linha[5],
                    }
                    for linha in linhas
                ]
        finally:
            cls._devolver_conexao(pool_, conexao)
