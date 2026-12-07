import asyncio
import hmac
import math
import os
import time
from contextlib import asynccontextmanager
from datetime import datetime, timedelta, timezone
from typing import Literal

from fastapi import Depends, FastAPI, Header, HTTPException, Query, WebSocket
from fastapi import WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware

from ingestor.analise import (
    JANELA_PADRAO,
    LIMIAR_DESVIOS_PADRAO,
    gerar_metricas,
)
from ingestor.catalogo import CURRICULO_DSM, EVENTOS_PUBLICADOS
from ingestor.repositorio_postgres import RepositorioPostgres

INTERVALO_ATUALIZACAO_SEGUNDOS = 1
JANELA_MINUTOS_MINIMA = 1
JANELA_MINUTOS_MAXIMA = 60
CACHE_METRICAS_SEGUNDOS = 0.5


def _token_configurado():
    return os.getenv("ADMIN_API_TOKEN")


def _extrair_token(authorization):
    if not authorization:
        return None
    esquema, separador, token = authorization.partition(" ")
    if esquema.lower() != "bearer" or not separador or not token:
        return None
    return token


def _token_valido(authorization):
    token_configurado = _token_configurado()
    token_recebido = _extrair_token(authorization)
    return (
        bool(token_configurado)
        and token_recebido is not None
        and hmac.compare_digest(
            token_configurado.encode("utf-8"),
            token_recebido.encode("utf-8"),
        )
    )


def _validar_admin(authorization: str | None = Header(default=None)):
    if not _token_configurado():
        raise HTTPException(
            status_code=503,
            detail="ADMIN_API_TOKEN não está configurado.",
        )
    if not _token_valido(authorization):
        raise HTTPException(
            status_code=401,
            detail="Token administrativo ausente ou inválido.",
            headers={"WWW-Authenticate": "Bearer"},
        )


def criar_app(repositorio=None):
    repositorio_proprio = repositorio is None
    if repositorio is None:
        repositorio = RepositorioPostgres()
    limiar_desvios = _obter_limiar_desvios()

    @asynccontextmanager
    async def lifespan(_app):
        yield
        if repositorio_proprio:
            await repositorio.fechar()

    app = FastAPI(
        title="DSM Conecta - API de Métricas",
        version="1.0.0",
        openapi_url="/api/v1/openapi.json",
        docs_url="/api/v1/docs",
        lifespan=lifespan,
    )
    allowed_origins = [
        origin.strip()
        for origin in os.getenv(
            "CORS_ALLOWED_ORIGINS",
            "http://localhost,http://127.0.0.1,"
            "http://localhost:3000,http://localhost:5173,"
            "http://localhost:8000",
        ).split(",")
        if origin.strip()
    ]
    app.add_middleware(
        CORSMiddleware,
        allow_origins=allowed_origins,
        allow_origin_regex=r"https?://(localhost|127\.0\.0\.1)(:\d+)?",
        allow_credentials=False,
        allow_methods=["GET", "OPTIONS"],
        allow_headers=["Authorization", "Accept", "Content-Type"],
    )
    cache_metricas = {}
    locks_metricas = {}

    async def metricas(janela_minutos):
        chave = janela_minutos
        lock = locks_metricas.setdefault(chave, asyncio.Lock())
        async with lock:
            agora_monotono = time.monotonic()
            cache = cache_metricas.get(chave)
            if (
                cache is not None
                and agora_monotono - cache["at"] < CACHE_METRICAS_SEGUNDOS
            ):
                return cache["valor"]
            agora = datetime.now(timezone.utc)
            janela = timedelta(minutes=janela_minutos)
            eventos = await repositorio.listar_desde(agora - janela)
            valor = gerar_metricas(
                eventos,
                agora=agora,
                janela=janela,
                limiar_desvios=limiar_desvios,
            )
            cache_metricas[chave] = {
                "at": time.monotonic(),
                "valor": valor,
            }
            return valor

    @app.get("/health")
    async def health():
        return {"status": "ok"}

    @app.get("/course/curriculum")
    async def obter_matriz_curricular():
        return CURRICULO_DSM

    @app.get("/events")
    async def obter_eventos(
        category: Literal["EVENTO", "PRAZO", "PROCESSO_SELETIVO"] | None = Query(
            default=None,
        ),
    ):
        return [
            evento
            for evento in EVENTOS_PUBLICADOS
            if category is None or evento["category"] == category
        ]

    @app.get("/api/v1/content")
    async def listar_conteudo():
        return await repositorio.listar_conteudo()

    @app.get(
        "/api/v1/metrics/summary",
        dependencies=[Depends(_validar_admin)],
    )
    async def obter_resumo_metricas(
        window_minutes: int = Query(
            default=int(JANELA_PADRAO.total_seconds() // 60),
            ge=JANELA_MINUTOS_MINIMA,
            le=JANELA_MINUTOS_MAXIMA,
        ),
    ):
        return await metricas(window_minutes)

    @app.get(
        "/api/v1/metrics/content-ranking",
        dependencies=[Depends(_validar_admin)],
    )
    async def obter_ranking_conteudo(
        window_minutes: int = Query(
            default=int(JANELA_PADRAO.total_seconds() // 60),
            ge=JANELA_MINUTOS_MINIMA,
            le=JANELA_MINUTOS_MAXIMA,
        ),
    ):
        resumo = await metricas(window_minutes)
        return {
            "window_seconds": resumo["window_seconds"],
            "content_ranking": resumo["content_ranking"],
        }

    @app.get(
        "/api/v1/metrics/quiz-distribution",
        dependencies=[Depends(_validar_admin)],
    )
    async def obter_distribuicao_questionario(
        window_minutes: int = Query(
            default=int(JANELA_PADRAO.total_seconds() // 60),
            ge=JANELA_MINUTOS_MINIMA,
            le=JANELA_MINUTOS_MAXIMA,
        ),
    ):
        resumo = await metricas(window_minutes)
        return {
            "window_seconds": resumo["window_seconds"],
            "quiz_distribution": resumo["quiz_distribution"],
        }

    @app.get(
        "/api/v1/metrics/anomalies",
        dependencies=[Depends(_validar_admin)],
    )
    async def obter_analise_anomalias(
        window_minutes: int = Query(
            default=int(JANELA_PADRAO.total_seconds() // 60),
            ge=JANELA_MINUTOS_MINIMA,
            le=JANELA_MINUTOS_MAXIMA,
        ),
    ):
        resumo = await metricas(window_minutes)
        return resumo["analysis"]

    @app.websocket("/api/v1/ws/metrics")
    async def websocket_metricas(websocket: WebSocket, window_minutes: int = 5):
        authorization = websocket.headers.get("authorization")
        if not _token_configurado():
            await websocket.close(code=1011, reason="API token não configurado")
            return
        if not _token_valido(authorization):
            await websocket.close(code=1008, reason="Token inválido")
            return
        if not JANELA_MINUTOS_MINIMA <= window_minutes <= JANELA_MINUTOS_MAXIMA:
            await websocket.close(code=1008, reason="Janela fora do limite")
            return

        await websocket.accept()
        try:
            while True:
                await websocket.send_json(await metricas(window_minutes))
                await asyncio.sleep(INTERVALO_ATUALIZACAO_SEGUNDOS)
        except WebSocketDisconnect:
            return

    return app


def _obter_limiar_desvios():
    valor = os.getenv("ANALYSIS_SIGMA_THRESHOLD")
    if valor is None:
        return LIMIAR_DESVIOS_PADRAO
    try:
        limiar = float(valor)
    except ValueError as erro:
        raise ValueError(
            "ANALYSIS_SIGMA_THRESHOLD deve ser um número positivo."
        ) from erro
    if not math.isfinite(limiar) or limiar <= 0:
        raise ValueError(
            "ANALYSIS_SIGMA_THRESHOLD deve ser um número positivo."
        )
    return limiar


app = criar_app()
