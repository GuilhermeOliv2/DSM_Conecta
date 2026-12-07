from datetime import datetime, timedelta, timezone

import pytest
from fastapi.testclient import TestClient

from API.auth import issue_access_token
from API.main import app

client = TestClient(app)


def _eventos(_since):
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


@pytest.fixture
def token(monkeypatch):
    monkeypatch.setenv("API_ADMIN_USERNAME", "coordenacao")
    monkeypatch.setenv("API_ADMIN_PASSWORD", "senha-de-teste")
    monkeypatch.setenv("JWT_SECRET", "s" * 32)
    monkeypatch.delenv("ANALYSIS_SIGMA_THRESHOLD", raising=False)
    monkeypatch.setattr("API.main.list_events_since", _eventos)
    return issue_access_token("coordenacao")[0]


def test_matriz_curricular_retorna_as_40_disciplinas_agrupadas():
    resposta = client.get("/api/v1/course/curriculum")

    assert resposta.status_code == 200
    semestres = resposta.json()
    assert [s["semester"] for s in semestres] == list(range(1, 7))
    assert [len(s["subjects"]) for s in semestres] == [6, 6, 7, 7, 7, 7]


def test_eventos_aceitam_filtro_de_categoria():
    todos = client.get("/api/v1/events")
    filtrados = client.get("/api/v1/events?category=EVENTO")

    assert todos.status_code == 200
    assert filtrados.status_code == 200
    assert all(e["category"] == "EVENTO" for e in filtrados.json())


def test_eventos_rejeitam_categoria_desconhecida():
    assert client.get("/api/v1/events?category=INVALIDA").status_code == 422


def test_analise_exige_token():
    assert client.get("/api/v1/metrics/analysis").status_code == 401


def test_analise_agrega_ranking_questionario_e_anomalias(token):
    resposta = client.get(
        "/api/v1/metrics/analysis?window_minutes=5",
        headers={"Authorization": f"Bearer {token}"},
    )

    assert resposta.status_code == 200
    corpo = resposta.json()
    assert corpo["active_visitors"] == 1
    assert corpo["presences"] == 1
    assert corpo["content_ranking"] == [{"content": "matriz", "accesses": 1}]
    assert corpo["quiz_distribution"] == {"DATA_SCIENCE": 1}
    assert corpo["analysis"]["anomaly_detected"] is True


def test_analise_rejeita_janela_fora_do_limite(token):
    resposta = client.get(
        "/api/v1/metrics/analysis?window_minutes=0",
        headers={"Authorization": f"Bearer {token}"},
    )

    assert resposta.status_code == 422


def test_limiar_estatistico_invalido_indisponibiliza_analise(token, monkeypatch):
    monkeypatch.setenv("ANALYSIS_SIGMA_THRESHOLD", "0")

    resposta = client.get(
        "/api/v1/metrics/analysis",
        headers={"Authorization": f"Bearer {token}"},
    )

    assert resposta.status_code == 503


def test_websocket_envia_analise_com_token_na_url(token):
    with client.websocket_connect(f"/api/v1/ws/metrics?token={token}") as ws:
        resumo = ws.receive_json()

    assert resumo["content_ranking"][0]["content"] == "matriz"


def test_websocket_recusa_token_invalido(token):
    with pytest.raises(Exception):
        with client.websocket_connect("/api/v1/ws/metrics?token=invalido") as ws:
            ws.receive_json()
