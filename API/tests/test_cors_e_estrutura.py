from fastapi import FastAPI, HTTPException
from fastapi.testclient import TestClient

from API.main import app, configure_cors

client = TestClient(app)


def _preflight(test_client, origin):
    return test_client.options(
        "/api/v1/content",
        headers={
            "Origin": origin,
            "Access-Control-Request-Method": "GET",
            "Access-Control-Request-Headers": "authorization,content-type",
        },
    )


def test_cors_allows_local_web_app_on_any_port():
    for origin in ("http://localhost:51234", "http://127.0.0.1:8766"):
        response = _preflight(client, origin)

        assert response.status_code == 200
        assert response.headers["access-control-allow-origin"] == origin


def test_cors_rejects_unknown_origin():
    response = _preflight(client, "http://localhost.exemplo.com")

    assert "access-control-allow-origin" not in response.headers


def test_cors_allows_origins_from_environment(monkeypatch):
    monkeypatch.setenv(
        "API_CORS_ORIGINS", "https://conecta.exemplo.com, https://outro.exemplo.com"
    )
    other_app = FastAPI()
    configure_cors(other_app)

    response = _preflight(TestClient(other_app), "https://outro.exemplo.com")

    assert response.headers["access-control-allow-origin"] == (
        "https://outro.exemplo.com"
    )


def test_cors_supports_legacy_environment_variable(monkeypatch):
    monkeypatch.delenv("API_CORS_ORIGINS", raising=False)
    monkeypatch.setenv("CORS_ALLOWED_ORIGINS", "https://app.exemplo.com")
    other_app = FastAPI()
    configure_cors(other_app)

    response = _preflight(TestClient(other_app), "https://app.exemplo.com")

    assert response.headers["access-control-allow-origin"] == (
        "https://app.exemplo.com"
    )


def test_startup_creates_content_table(monkeypatch):
    executed = []

    class FakeConnection:
        def __enter__(self):
            return self

        def __exit__(self, *_args):
            return False

        def execute(self, sql):
            executed.append(sql)

    monkeypatch.setattr("API.database.get_connection", FakeConnection)

    with TestClient(app):
        pass

    assert len(executed) == 1
    assert "CREATE TABLE IF NOT EXISTS app_content" in executed[0]


def test_startup_survives_unavailable_database(monkeypatch):
    def unavailable():
        raise HTTPException(status_code=503, detail="Banco de dados indisponível.")

    monkeypatch.setattr("API.database.get_connection", unavailable)

    with TestClient(app) as started:
        response = started.get("/health")

    assert response.status_code == 200
