from datetime import datetime, timezone
import uuid

from fastapi.testclient import TestClient

from API.auth import verify_access_token
from API.charts import MetricChart, render_metric_chart
from API.main import app

client = TestClient(app)


def _mock_metrics_database(monkeypatch):
    class FakeCursor:
        def __init__(self, *, row=None, rows=None):
            self.row = row
            self.rows = rows or []

        def fetchone(self):
            return self.row

        def fetchall(self):
            return self.rows

    class FakeConnection:
        def __enter__(self):
            return self

        def __exit__(self, *_args):
            return False

        def execute(self, query, _params=()):
            if "date_trunc('day', started_at)" in query:
                return FakeCursor(
                    rows=[
                        {
                            "bucket": datetime(
                                2026, 12, 1, tzinfo=timezone.utc
                            ),
                            "value": 2,
                        }
                    ]
                )
            if "FROM visitor_session" in query and "platform" in query:
                return FakeCursor(
                    rows=[
                        {"platform": "Android", "total": 3},
                        {"platform": "Web", "total": 1},
                    ]
                )
            if "AS total_events" in query:
                return FakeCursor(
                    row={
                        "total_events": 12,
                        "unique_sessions": 3,
                        "presence_events": 4,
                        "sensor_readings": 6,
                    }
                )
            if "FROM visitor_session" in query:
                return FakeCursor(row={"total": 2})
            if "SELECT category," in query and "ORDER BY occurred_at DESC" in query:
                return FakeCursor(
                    rows=[
                        {
                            "category": "interacao",
                            "occurred_at": datetime(2026, 12, 1, tzinfo=timezone.utc),
                            "screen": "home",
                        }
                    ]
                )
            if "payload ->> 'tela' AS screen" in query:
                return FakeCursor(
                    rows=[{"screen": "home", "access_count": 7}]
                )
            if "category = 'presenca'" in query:
                return FakeCursor(
                    rows=[
                        {
                            "bucket": datetime(
                                2026, 12, 1, tzinfo=timezone.utc
                            ),
                            "value": 4,
                        }
                    ]
                )
            return FakeCursor(
                rows=[
                    {
                        "bucket": datetime(2026, 12, 1, tzinfo=timezone.utc),
                        "value": 5,
                    }
                ]
            )

    monkeypatch.setattr("API.main.get_connection", FakeConnection)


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
    assert "/api/v1/metrics/dashboard" in specification["paths"]
    assert "/api/v1/metrics/charts/{chart}" in specification["paths"]
    assert "/api/v1/telemetry/session" in specification["paths"]
    assert "/api/v1/telemetry/events/sensor" in specification["paths"]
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


def test_metric_charts_require_bearer_and_return_pngs(monkeypatch):
    monkeypatch.setenv("API_ADMIN_USERNAME", "coordenacao")
    monkeypatch.setenv("API_ADMIN_PASSWORD", "senha-de-teste")
    monkeypatch.setenv("JWT_SECRET", "s" * 32)
    _mock_metrics_database(monkeypatch)

    path = "/api/v1/metrics/charts/active-users"
    assert client.get(path).status_code == 401

    token_response = client.post(
        "/api/v1/auth/token",
        json={"username": "coordenacao", "password": "senha-de-teste"},
    )
    token = token_response.json()["access_token"]
    headers = {"Authorization": f"Bearer {token}"}

    for chart in (
        "active-users",
        "platforms",
        "event-presence",
        "sensor-readings",
    ):
        response = client.get(
            f"/api/v1/metrics/charts/{chart}",
            headers=headers,
        )

        assert response.status_code == 200
        assert response.headers["content-type"] == "image/png"
        assert response.content.startswith(b"\x89PNG\r\n\x1a\n")


def test_dashboard_returns_metrics_from_application_events(monkeypatch):
    monkeypatch.setenv("API_ADMIN_USERNAME", "coordenacao")
    monkeypatch.setenv("API_ADMIN_PASSWORD", "senha-de-teste")
    monkeypatch.setenv("JWT_SECRET", "s" * 32)
    _mock_metrics_database(monkeypatch)
    assert client.get("/api/v1/metrics/dashboard").status_code == 401
    token_response = client.post(
        "/api/v1/auth/token",
        json={"username": "coordenacao", "password": "senha-de-teste"},
    )
    headers = {
        "Authorization": f"Bearer {token_response.json()['access_token']}"
    }

    response = client.get(
        "/api/v1/metrics/dashboard",
        headers=headers,
        params={"window_days": 30},
    )

    assert response.status_code == 200
    body = response.json()
    assert body["window_days"] == 30
    assert body["active_users"] == 2
    assert body["total_events"] == 12
    assert body["unique_sessions"] == 3
    assert body["presence_events"] == 4
    assert body["sensor_readings"] == 6
    assert body["recent_events"][0]["screen"] == "home"
    assert body["top_screens"] == [{"screen": "home", "access_count": 7}]


def test_empty_metric_charts_render_without_sample_values():
    for chart in MetricChart:
        image = render_metric_chart(chart, [], window_days=30)

        assert image.startswith(b"\x89PNG\r\n\x1a\n")


def test_app_sensor_telemetry_requires_consent_and_persists_event(monkeypatch):
    session_id = uuid.uuid4()
    consent_id = uuid.uuid4()
    event_id = "sensor-session-123"
    state = {"consent": False, "queries": []}

    class FakeCursor:
        def __init__(self, row=None):
            self.row = row
            self.rowcount = 1

        def fetchone(self):
            return self.row

    class FakeConnection:
        def __enter__(self):
            return self

        def __exit__(self, *_args):
            return False

        def execute(self, query, params=()):
            state["queries"].append((query, params))
            if "FROM visitor_session" in query and query.lstrip().startswith("SELECT"):
                return FakeCursor({"id": session_id})
            if "FROM consent_record" in query and query.lstrip().startswith("SELECT"):
                return FakeCursor(
                    {"id": consent_id} if state["consent"] else None
                )
            if "INSERT INTO consent_record" in query:
                state["consent"] = True
                return FakeCursor()
            if "INSERT INTO telemetry_event_dedup" in query:
                return FakeCursor({"event_id": params[0]})
            if "UPDATE consent_record" in query:
                state["consent"] = False
                return FakeCursor({"id": consent_id})
            return FakeCursor()

    monkeypatch.setattr("API.main.get_connection", FakeConnection)
    session_response = client.post(
        "/api/v1/telemetry/session",
        json={"platform": "Web"},
    )
    assert session_response.status_code == 201
    session_token = session_response.json()["session_token"]
    headers = {"Authorization": f"Bearer {session_token}"}
    event = {
        "event_id": event_id,
        "occurred_at": "2026-12-06T12:00:00Z",
        "latitude": -23.5,
        "longitude": -46.6,
        "accuracy_meters": 10,
        "lux": 90,
        "accelerometer_x": 0.1,
        "accelerometer_y": 0.2,
        "accelerometer_z": 9.8,
    }

    denied = client.post(
        "/api/v1/telemetry/events/sensor",
        headers=headers,
        json=event,
    )
    assert denied.status_code == 403

    consent_response = client.post(
        "/api/v1/telemetry/session/consent",
        headers=headers,
        json={"granted": True},
    )
    assert consent_response.status_code == 200
    accepted = client.post(
        "/api/v1/telemetry/events/sensor",
        headers=headers,
        json=event,
    )
    assert accepted.status_code == 200
    assert accepted.json() == {"accepted": True}
    event_insert = next(
        params
        for query, params in state["queries"]
        if "INSERT INTO telemetry_event (" in query
    )
    assert event_insert[0] == event_id
    assert event_insert[1] == str(session_id)
    assert event_insert[2] == consent_id
    assert event_insert[4].obj == {
        "lux": 90,
        "accelerometer_x": 0.1,
        "accelerometer_y": 0.2,
        "accelerometer_z": 9.8,
    }

    ended = client.post(
        "/api/v1/telemetry/session/end",
        headers=headers,
    )
    assert ended.status_code == 200
    assert ended.json() == {"ended": True}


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
