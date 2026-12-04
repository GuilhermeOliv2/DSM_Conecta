import asyncio
from datetime import datetime, timedelta, timezone

from httpx import ASGITransport, AsyncClient
from fastapi.testclient import TestClient
import pytest

from ingestor.api import _token_valido, criar_app


class RepositorioFalso:
    async def listar_desde(self, instante):
        agora = datetime.now(timezone.utc)
        return [
            {
                "event_id": "evt-1",
                "session_id": "sess-1",
                "category": "interacao",
                "origin": "app",
                "timestamp": agora - timedelta(seconds=10),
                "payload": {"tela": "matriz"},
            },
            {
                "event_id": "evt-2",
                "session_id": "sess-2",
                "category": "presenca",
                "origin": "totem",
                "timestamp": agora - timedelta(seconds=20),
                "payload": {},
            },
            {
                "event_id": "evt-3",
                "session_id": "sess-1",
                "category": "quiz",
                "origin": "app",
                "timestamp": agora - timedelta(seconds=5),
                "payload": {"profile": "DATA_SCIENCE"},
            },
        ]


def test_rotas_de_metricas_exigem_token(monkeypatch):
    monkeypatch.setenv("ADMIN_API_TOKEN", "token-seguro")
    cliente = TestClient(criar_app(RepositorioFalso()))

    resposta = cliente.get("/api/v1/metrics/summary")

    assert resposta.status_code == 401
    assert resposta.headers["www-authenticate"] == "Bearer"


def test_resumo_agrega_metricas_com_token_valido(monkeypatch):
    monkeypatch.setenv("ADMIN_API_TOKEN", "token-seguro")
    cliente = TestClient(criar_app(RepositorioFalso()))

    resposta = cliente.get(
        "/api/v1/metrics/summary",
        headers={"Authorization": "Bearer token-seguro"},
    )

    assert resposta.status_code == 200
    assert resposta.json()["active_visitors"] == 1
    assert resposta.json()["presences"] == 1
    assert resposta.json()["content_ranking"] == [
        {"content": "matriz", "accesses": 1}
    ]
    assert resposta.json()["quiz_distribution"] == {"DATA_SCIENCE": 1}


def test_requisicoes_concorrentes_compartilham_calculo_de_metricas(monkeypatch):
    class RepositorioLento:
        chamadas = 0

        async def listar_desde(self, instante):
            self.chamadas += 1
            await asyncio.sleep(0.05)
            return []

    monkeypatch.setenv("ADMIN_API_TOKEN", "token-seguro")
    repositorio = RepositorioLento()
    app = criar_app(repositorio)

    async def obter_resumos():
        async with AsyncClient(
            transport=ASGITransport(app=app),
            base_url="http://test",
        ) as cliente:
            return await asyncio.gather(
                *(
                    cliente.get(
                        "/api/v1/metrics/summary",
                        headers={"Authorization": "Bearer token-seguro"},
                    )
                    for _ in range(10)
                )
            )

    respostas = asyncio.run(obter_resumos())

    assert all(resposta.status_code == 200 for resposta in respostas)
    assert repositorio.chamadas == 1


def test_token_administrativo_com_caracteres_unicode_e_comparado_sem_erro(
    monkeypatch,
):
    monkeypatch.setenv("ADMIN_API_TOKEN", "tóken-seguro")

    assert _token_valido("Bearer tóken-seguro")
    assert not _token_valido("Bearer token-incorreto")


def test_rotas_metricas_indicam_token_nao_configurado(monkeypatch):
    monkeypatch.delenv("ADMIN_API_TOKEN", raising=False)
    cliente = TestClient(criar_app(RepositorioFalso()))

    resposta = cliente.get(
        "/api/v1/metrics/summary",
        headers={"Authorization": "Bearer qualquer"},
    )

    assert resposta.status_code == 503
    assert resposta.json()["detail"] == "ADMIN_API_TOKEN não está configurado."


def test_janela_de_consulta_fora_do_limite_e_rejeitada(monkeypatch):
    monkeypatch.setenv("ADMIN_API_TOKEN", "token-seguro")
    cliente = TestClient(criar_app(RepositorioFalso()))

    resposta = cliente.get(
        "/api/v1/metrics/summary?window_minutes=0",
        headers={"Authorization": "Bearer token-seguro"},
    )

    assert resposta.status_code == 422


def test_websocket_envia_resumo_com_token(monkeypatch):
    monkeypatch.setenv("ADMIN_API_TOKEN", "token-seguro")
    cliente = TestClient(criar_app(RepositorioFalso()))

    with cliente.websocket_connect(
        "/api/v1/ws/metrics",
        headers={"Authorization": "Bearer token-seguro"},
    ) as websocket:
        resumo = websocket.receive_json()

    assert resumo["active_visitors"] == 1
    assert resumo["content_ranking"][0]["content"] == "matriz"


def test_rotas_especializadas_retornam_metricas_calculadas(monkeypatch):
    monkeypatch.setenv("ADMIN_API_TOKEN", "token-seguro")
    cliente = TestClient(criar_app(RepositorioFalso()))
    headers = {"Authorization": "Bearer token-seguro"}

    ranking = cliente.get(
        "/api/v1/metrics/content-ranking",
        headers=headers,
    )
    questionario = cliente.get(
        "/api/v1/metrics/quiz-distribution",
        headers=headers,
    )
    anomalias = cliente.get(
        "/api/v1/metrics/anomalies",
        headers=headers,
    )

    assert ranking.json()["content_ranking"] == [
        {"content": "matriz", "accesses": 1}
    ]
    assert questionario.json()["quiz_distribution"] == {"DATA_SCIENCE": 1}
    assert anomalias.json()["anomaly_detected"] is True


def test_limiar_estatistico_invalido_impede_criar_api(monkeypatch):
    monkeypatch.setenv("ANALYSIS_SIGMA_THRESHOLD", "0")

    with pytest.raises(ValueError, match="deve ser um número positivo"):
        criar_app(RepositorioFalso())


def test_health_e_publico(monkeypatch):
    monkeypatch.delenv("ADMIN_API_TOKEN", raising=False)
    cliente = TestClient(criar_app(RepositorioFalso()))

    resposta = cliente.get("/health")

    assert resposta.status_code == 200
    assert resposta.json() == {"status": "ok"}


def test_cors_permite_origem_configurada(monkeypatch):
    monkeypatch.setenv("ADMIN_API_TOKEN", "token-seguro")
    monkeypatch.setenv("CORS_ALLOWED_ORIGINS", "http://localhost:5173")
    cliente = TestClient(criar_app(RepositorioFalso()))

    resposta = cliente.options(
        "/api/v1/metrics/summary",
        headers={
            "Origin": "http://localhost:5173",
            "Access-Control-Request-Method": "GET",
            "Access-Control-Request-Headers": "Authorization",
        },
    )

    assert resposta.status_code == 200
    assert resposta.headers["access-control-allow-origin"] == (
        "http://localhost:5173"
    )
