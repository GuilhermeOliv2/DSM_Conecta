from pathlib import Path

import yaml

from ingestor.api import criar_app


ROOT = Path(__file__).resolve().parents[2]
CONTRATO = ROOT / "docs" / "openapi.yaml"


def test_openapi_estatico_lista_rotas_reais_implementadas(monkeypatch):
    monkeypatch.setenv("ADMIN_API_TOKEN", "token-teste")
    spec = yaml.safe_load(CONTRATO.read_text(encoding="utf-8"))

    assert spec["openapi"].startswith("3.")
    assert "/health" in spec["paths"]
    assert "/api/v1/ws/metrics" in spec["paths"]
    assert "/api/v1/metrics/summary" in spec["paths"]
    assert "/api/v1/metrics/content-ranking" in spec["paths"]
    assert "/api/v1/metrics/quiz-distribution" in spec["paths"]
    assert "/api/v1/metrics/anomalies" in spec["paths"]
    assert "/api/v1/content" in spec["paths"]
    assert spec["paths"]["/course/curriculum"]["get"][
        "x-implementation-status"
    ] == "implemented"
    assert spec["paths"]["/events"]["get"]["x-implementation-status"] == (
        "implemented"
    )
    assert (
        spec["paths"]["/api/v1/content"]["get"]["x-implementation-status"]
        == "implemented"
    )

    assert spec["paths"]["/api/v1/ws/metrics"]["get"]["x-websocket"]["url"] == (
        "/api/v1/ws/metrics"
    )

    for caminho in (
        "/api/v1/metrics/summary",
        "/api/v1/metrics/content-ranking",
        "/api/v1/metrics/quiz-distribution",
        "/api/v1/metrics/anomalies",
    ):
        operacao = spec["paths"][caminho]["get"]
        assert operacao["x-implementation-status"] == "implemented"
        assert operacao["security"] == [{"BearerAuth": []}]


def test_fastapi_openapi_gerada_contem_endpoints_reais(monkeypatch):
    monkeypatch.setenv("ADMIN_API_TOKEN", "token-teste")

    class RepositorioFalso:
        async def listar_desde(self, instante):
            return []

    spec = criar_app(RepositorioFalso()).openapi()

    assert "/health" in spec["paths"]
    assert "/api/v1/metrics/summary" in spec["paths"]
    assert "/api/v1/metrics/content-ranking" in spec["paths"]
    assert "/api/v1/metrics/quiz-distribution" in spec["paths"]
    assert "/api/v1/metrics/anomalies" in spec["paths"]
    assert "/api/v1/content" in spec["paths"]
    assert "/course/curriculum" in spec["paths"]
    assert "/events" in spec["paths"]
    assert "/api/v1/openapi.json" not in spec["paths"]
