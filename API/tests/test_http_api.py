from datetime import datetime, timezone

from fastapi.testclient import TestClient

from API.auth import verify_access_token
from API.main import app

client = TestClient(app)


def test_health_endpoint_is_available_without_database():
    response = client.get("/health")

    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_openapi_documents_versioned_routes():
    response = client.get("/openapi.json")

    assert response.status_code == 200
    specification = response.json()
    assert "/api/v1/content" in specification["paths"]
    assert "/api/v1/metrics/summary" in specification["paths"]
    assert "HTTPBearer" in specification["components"]["securitySchemes"]


def test_admin_write_requires_bearer_token():
    response = client.post(
        "/api/v1/admin/content",
        json={
            "title": "Matriz",
            "description": "Descrição da matriz.",
            "category": "curso",
        },
    )

    assert response.status_code == 401


def test_admin_write_rejects_malformed_bearer_token(monkeypatch):
    monkeypatch.setenv("API_ADMIN_USERNAME", "coordenacao")
    monkeypatch.setenv("API_ADMIN_PASSWORD", "senha-de-teste")
    monkeypatch.setenv("JWT_SECRET", "s" * 32)

    response = client.post(
        "/api/v1/admin/content",
        headers={"Authorization": "Bearer not-a-token"},
        json={
            "title": "Matriz",
            "description": "Descrição da matriz.",
            "category": "curso",
        },
    )

    assert response.status_code == 401


def test_login_issues_signed_token(monkeypatch):
    monkeypatch.setenv("API_ADMIN_USERNAME", "coordenacao")
    monkeypatch.setenv("API_ADMIN_PASSWORD", "senha-de-teste")
    monkeypatch.setenv("JWT_SECRET", "s" * 32)
    monkeypatch.setenv("JWT_EXPIRE_MINUTES", "30")

    response = client.post(
        "/api/v1/auth/token",
        json={"username": "coordenacao", "password": "senha-de-teste"},
    )

    assert response.status_code == 200
    body = response.json()
    assert body["token_type"] == "bearer"
    assert body["expires_in"] == 1800
    assert verify_access_token(body["access_token"]) == "coordenacao"


def test_login_rejects_invalid_password(monkeypatch):
    monkeypatch.setenv("API_ADMIN_USERNAME", "coordenacao")
    monkeypatch.setenv("API_ADMIN_PASSWORD", "senha-de-teste")
    monkeypatch.setenv("JWT_SECRET", "s" * 32)

    response = client.post(
        "/api/v1/auth/token",
        json={"username": "coordenacao", "password": "incorreta"},
    )

    assert response.status_code == 401


def test_public_content_reads_published_rows(monkeypatch):
    class FakeCursor:
        def fetchall(self):
            return [
                {
                    "id": "de1bbfe6-4a81-4e8d-a5ef-9bcb7bced12b",
                    "title": "Matriz",
                    "description": "Matriz curricular.",
                    "category": "curso",
                    "image_url": None,
                    "is_published": True,
                    "created_at": datetime(2026, 1, 1, tzinfo=timezone.utc),
                    "updated_at": datetime(2026, 1, 1, tzinfo=timezone.utc),
                }
            ]

    class FakeConnection:
        def __enter__(self):
            return self

        def __exit__(self, *_args):
            return False

        def execute(self, *_args):
            return FakeCursor()

    monkeypatch.setattr("API.main.get_connection", FakeConnection)

    response = client.get("/api/v1/content")

    assert response.status_code == 200
    assert response.json()[0]["title"] == "Matriz"
