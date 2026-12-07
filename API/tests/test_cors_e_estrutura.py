from fastapi import FastAPI
from fastapi.testclient import TestClient

from API.main import configure_cors


def _preflight(test_client, origin):
    return test_client.options(
        "/api/v1/content",
        headers={
            "Origin": origin,
            "Access-Control-Request-Method": "GET",
            "Access-Control-Request-Headers": "authorization,content-type",
        },
    )


def test_cors_allows_configured_origins():
    application = FastAPI()
    configure_cors(
        application,
        "https://conecta.exemplo.com, https://outro.exemplo.com",
    )

    response = _preflight(
        TestClient(application),
        "https://outro.exemplo.com",
    )

    assert response.status_code == 200
    assert response.headers["access-control-allow-origin"] == (
        "https://outro.exemplo.com"
    )


def test_cors_rejects_unconfigured_origin():
    application = FastAPI()
    configure_cors(application, "https://conecta.exemplo.com")

    response = _preflight(
        TestClient(application),
        "https://desconhecido.exemplo.com",
    )

    assert "access-control-allow-origin" not in response.headers
