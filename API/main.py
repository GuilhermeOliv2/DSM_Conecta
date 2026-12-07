import asyncio
import hmac
import logging
import math
import os
import secrets
import uuid
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from datetime import datetime, timedelta, timezone
from typing import Literal

import psycopg
from fastapi import (
    Depends,
    FastAPI,
    HTTPException,
    Query,
    Response,
    WebSocket,
    WebSocketDisconnect,
    status,
)
from fastapi.middleware.cors import CORSMiddleware
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import AwareDatetime, BaseModel, ConfigDict, Field
from psycopg.types.json import Jsonb

from API.analise import JANELA_PADRAO, LIMIAR_DESVIOS_PADRAO, gerar_metricas
from API.auth import issue_access_token, require_admin, verify_access_token
from API.catalogo import CURRICULO_DSM, EVENTOS_PUBLICADOS
from API.charts import MetricChart, render_metric_chart
from API.database import create_schema, get_connection

logger = logging.getLogger(__name__)


@asynccontextmanager
async def lifespan(_: FastAPI) -> AsyncIterator[None]:
    create_schema()
    yield


def configure_cors(application: FastAPI, origins: str | None = None) -> None:
    configured_origins = origins
    if configured_origins is None:
        configured_origins = os.getenv("API_CORS_ORIGINS") or os.getenv(
            "CORS_ALLOWED_ORIGINS", ""
        )
    allowed_origins = [
        origin.strip() for origin in configured_origins.split(",") if origin.strip()
    ]
    application.add_middleware(
        CORSMiddleware,
        allow_origins=allowed_origins,
        allow_origin_regex=r"^https?://(?:localhost|127\.0\.0\.1)(?::\d+)?$",
        allow_methods=["GET", "POST"],
        allow_headers=["Authorization", "Content-Type"],
    )


app = FastAPI(
    title="DSM Conecta API",
    description=(
        "API versionada para conteúdo e métricas do DSM Conecta. "
        "A documentação interativa está disponível em /docs."
    ),
    version="1.0.0",
    lifespan=lifespan,
)
configure_cors(app)
app_session_bearer = HTTPBearer(auto_error=False, scheme_name="AppSessionBearer")


class TokenRequest(BaseModel):
    username: str = Field(min_length=1, max_length=128)
    password: str = Field(min_length=1, max_length=256)


class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    expires_in: int


class AppSessionInput(BaseModel):
    platform: Literal["Android", "iOS", "Web", "Windows", "macOS", "Linux", "Fuchsia"]


class AppSessionResponse(BaseModel):
    session_id: uuid.UUID
    session_token: str
    expires_at: datetime


class SensorConsentInput(BaseModel):
    granted: bool


class SensorConsentResponse(BaseModel):
    granted: bool
    consent_id: uuid.UUID | None


class SensorEventInput(BaseModel):
    event_id: str = Field(min_length=1, max_length=128)
    occurred_at: AwareDatetime
    latitude: float = Field(ge=-90, le=90)
    longitude: float = Field(ge=-180, le=180)
    accuracy_meters: float = Field(ge=0)
    lux: int | None = Field(default=None, ge=0)
    accelerometer_x: float | None = None
    accelerometer_y: float | None = None
    accelerometer_z: float | None = None


class SensorEventResponse(BaseModel):
    accepted: bool


class ContentInput(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    description: str = Field(min_length=1, max_length=5000)
    category: str = Field(min_length=1, max_length=80)
    image_url: str | None = Field(default=None, max_length=2048)
    is_published: bool = True


class ContentResponse(ContentInput):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    created_at: datetime
    updated_at: datetime


class MetricSummary(BaseModel):
    generated_at: datetime
    window_minutes: int
    active_visitors: int
    events_by_category: dict[str, int]


class DashboardRecentEvent(BaseModel):
    category: str
    occurred_at: datetime
    screen: str | None
    sensor_data: dict[str, int | float] | None = None


class DashboardScreen(BaseModel):
    screen: str
    access_count: int


class DashboardMetrics(BaseModel):
    generated_at: datetime
    window_days: int
    active_users: int
    total_events: int
    unique_sessions: int
    presence_events: int
    sensor_readings: int
    recent_events: list[DashboardRecentEvent]
    top_screens: list[DashboardScreen]


class RankingItem(BaseModel):
    content_name: str
    access_count: int


def require_app_session(
    credentials: HTTPAuthorizationCredentials | None = Depends(app_session_bearer),
) -> uuid.UUID:
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token de sessão do aplicativo obrigatório.",
            headers={"WWW-Authenticate": "Bearer"},
        )
    try:
        with get_connection() as connection:
            row = connection.execute(
                """
                SELECT id
                FROM visitor_session
                WHERE anonymous_token = %s
                  AND ended_at IS NULL
                  AND expires_at > now()
                """,
                (credentials.credentials,),
            ).fetchone()
    except psycopg.errors.UndefinedTable as error:
        raise _database_unavailable(error) from error
    if row is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Sessão do aplicativo inválida ou expirada.",
            headers={"WWW-Authenticate": "Bearer"},
        )
    return row["id"]


def _database_unavailable(error: psycopg.errors.UndefinedTable) -> HTTPException:
    logger.error("Tabela necessária para a API não existe: %s", error)
    return HTTPException(
        status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
        detail=(
            "Estrutura do banco incompleta; veja a seção "
            "\"Banco criado por uma versão antiga\" no README.md."
        ),
    )


@app.get("/health", tags=["sistema"])
def health() -> dict[str, str]:
    return {"status": "ok"}


@app.post(
    "/api/v1/auth/token",
    response_model=TokenResponse,
    tags=["autenticação"],
    responses={401: {"description": "Credenciais inválidas."}},
)
def create_token(credentials: TokenRequest) -> TokenResponse:
    username = os.getenv("API_ADMIN_USERNAME", "")
    password = os.getenv("API_ADMIN_PASSWORD", "")
    if not username or not password:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Credenciais administrativas não configuradas.",
        )

    username_matches = hmac.compare_digest(
        credentials.username.encode("utf-8"), username.encode("utf-8")
    )
    password_matches = hmac.compare_digest(
        credentials.password.encode("utf-8"), password.encode("utf-8")
    )
    if not (username_matches and password_matches):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Credenciais inválidas.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    token, expires_in = issue_access_token(username)
    return TokenResponse(access_token=token, expires_in=expires_in)


@app.post(
    "/api/v1/telemetry/session",
    response_model=AppSessionResponse,
    status_code=status.HTTP_201_CREATED,
    tags=["telemetria"],
)
def create_app_session(session: AppSessionInput) -> AppSessionResponse:
    now = datetime.now(timezone.utc)
    session_id = uuid.uuid4()
    session_token = secrets.token_urlsafe(32)
    expires_at = now + timedelta(minutes=2)
    try:
        with get_connection() as connection:
            connection.execute(
                """
                INSERT INTO visitor_session (
                    id, anonymous_token, platform, started_at, expires_at
                )
                VALUES (%s, %s, %s, %s, %s)
                """,
                (session_id, session_token, session.platform, now, expires_at),
            )
    except psycopg.errors.UndefinedTable as error:
        raise _database_unavailable(error) from error
    return AppSessionResponse(
        session_id=session_id,
        session_token=session_token,
        expires_at=expires_at,
    )


@app.post(
    "/api/v1/telemetry/session/consent",
    response_model=SensorConsentResponse,
    tags=["telemetria"],
)
def update_sensor_consent(
    consent: SensorConsentInput,
    session_id: uuid.UUID = Depends(require_app_session),
) -> SensorConsentResponse:
    now = datetime.now(timezone.utc)
    try:
        with get_connection() as connection:
            if consent.granted:
                row = connection.execute(
                    """
                    SELECT id
                    FROM consent_record
                    WHERE session_id = %s
                      AND consent_type = 'device_sensors'
                      AND granted = TRUE
                      AND revoked_at IS NULL
                    ORDER BY granted_at DESC
                    LIMIT 1
                    """,
                    (session_id,),
                ).fetchone()
                if row is None:
                    consent_id = uuid.uuid4()
                    connection.execute(
                        """
                        INSERT INTO consent_record (
                            id, session_id, consent_type, granted, granted_at,
                            policy_version
                        )
                        VALUES (%s, %s, 'device_sensors', TRUE, %s, '1.1')
                        """,
                        (consent_id, session_id, now),
                    )
                else:
                    consent_id = row["id"]
                return SensorConsentResponse(granted=True, consent_id=consent_id)

            row = connection.execute(
                """
                UPDATE consent_record
                SET revoked_at = %s
                WHERE id = (
                    SELECT id
                    FROM consent_record
                    WHERE session_id = %s
                      AND consent_type = 'device_sensors'
                      AND granted = TRUE
                      AND revoked_at IS NULL
                    ORDER BY granted_at DESC
                    LIMIT 1
                )
                RETURNING id
                """,
                (now, session_id),
            ).fetchone()
    except psycopg.errors.UndefinedTable as error:
        raise _database_unavailable(error) from error
    return SensorConsentResponse(
        granted=False,
        consent_id=row["id"] if row is not None else None,
    )


@app.post(
    "/api/v1/telemetry/events/sensor",
    response_model=SensorEventResponse,
    tags=["telemetria"],
)
def create_sensor_event(
    event: SensorEventInput,
    session_id: uuid.UUID = Depends(require_app_session),
) -> SensorEventResponse:
    try:
        with get_connection() as connection:
            consent = connection.execute(
                """
                SELECT id
                FROM consent_record
                WHERE session_id = %s
                  AND consent_type = 'device_sensors'
                  AND granted = TRUE
                  AND revoked_at IS NULL
                ORDER BY granted_at DESC
                LIMIT 1
                """,
                (session_id,),
            ).fetchone()
            if consent is None:
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="É necessário consentimento ativo para enviar sensores.",
                )

            dedup = connection.execute(
                """
                INSERT INTO telemetry_event_dedup (event_id)
                VALUES (%s)
                ON CONFLICT (event_id) DO NOTHING
                RETURNING event_id
                """,
                (event.event_id,),
            ).fetchone()
            if dedup is None:
                return SensorEventResponse(accepted=False)

            connection.execute(
                """
                UPDATE visitor_session
                SET expires_at = now() + INTERVAL '2 minutes'
                WHERE id = %s AND ended_at IS NULL
                """,
                (session_id,),
            )
            payload = event.model_dump(
                exclude={
                    "event_id",
                    "occurred_at",
                    "latitude",
                    "longitude",
                    "accuracy_meters",
                },
                exclude_none=True,
            )
            connection.execute(
                """
                INSERT INTO telemetry_event (
                    event_id, session_id, consent_id, category, origin, topic,
                    schema_version, occurred_at, payload, location_latitude,
                    location_longitude, location_accuracy
                )
                VALUES (
                    %s, %s, %s, 'sensor', 'app', 'dsm/prod/app/sensor/device',
                    '1.0', %s, %s, %s, %s, %s
                )
                """,
                (
                    event.event_id,
                    str(session_id),
                    consent["id"],
                    event.occurred_at,
                    Jsonb(payload),
                    event.latitude,
                    event.longitude,
                    event.accuracy_meters,
                ),
            )
    except psycopg.errors.UndefinedTable as error:
        raise _database_unavailable(error) from error
    return SensorEventResponse(accepted=True)


@app.post(
    "/api/v1/telemetry/session/end",
    tags=["telemetria"],
)
def end_app_session(
    session_id: uuid.UUID = Depends(require_app_session),
) -> dict[str, bool]:
    try:
        with get_connection() as connection:
            connection.execute(
                """
                UPDATE consent_record
                SET revoked_at = now()
                WHERE session_id = %s
                  AND consent_type = 'device_sensors'
                  AND granted = TRUE
                  AND revoked_at IS NULL
                """,
                (session_id,),
            )
            result = connection.execute(
                """
                UPDATE visitor_session
                SET ended_at = now(), expires_at = now()
                WHERE id = %s AND ended_at IS NULL
                """,
                (session_id,),
            )
    except psycopg.errors.UndefinedTable as error:
        raise _database_unavailable(error) from error
    return {"ended": result.rowcount > 0}


@app.get(
    "/api/v1/content",
    response_model=list[ContentResponse],
    tags=["conteúdo"],
)
def list_content() -> list[ContentResponse]:
    try:
        with get_connection() as connection:
            rows = connection.execute(
                """
                SELECT id, title, description, category, image_url,
                       is_published, created_at, updated_at
                FROM app_content
                WHERE is_published = TRUE
                ORDER BY created_at DESC
                """
            ).fetchall()
    except psycopg.errors.UndefinedTable as error:
        raise _database_unavailable(error) from error
    return [ContentResponse.model_validate(row) for row in rows]


@app.get(
    "/api/v1/content/{content_id}",
    response_model=ContentResponse,
    tags=["conteúdo"],
    responses={404: {"description": "Conteúdo não encontrado."}},
)
def get_content(content_id: uuid.UUID) -> ContentResponse:
    try:
        with get_connection() as connection:
            row = connection.execute(
                """
                SELECT id, title, description, category, image_url,
                       is_published, created_at, updated_at
                FROM app_content
                WHERE id = %s AND is_published = TRUE
                """,
                (content_id,),
            ).fetchone()
    except psycopg.errors.UndefinedTable as error:
        raise _database_unavailable(error) from error
    if row is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Conteúdo não encontrado.",
        )
    return ContentResponse.model_validate(row)


@app.post(
    "/api/v1/admin/content",
    response_model=ContentResponse,
    status_code=status.HTTP_201_CREATED,
    tags=["administração de conteúdo"],
    dependencies=[Depends(require_admin)],
)
def create_content(content: ContentInput) -> ContentResponse:
    content_id = uuid.uuid4()
    try:
        with get_connection() as connection:
            row = connection.execute(
                """
                INSERT INTO app_content
                    (id, title, description, category, image_url, is_published)
                VALUES (%s, %s, %s, %s, %s, %s)
                RETURNING id, title, description, category, image_url,
                          is_published, created_at, updated_at
                """,
                (
                    content_id,
                    content.title,
                    content.description,
                    content.category,
                    content.image_url,
                    content.is_published,
                ),
            ).fetchone()
    except psycopg.errors.UndefinedTable as error:
        raise _database_unavailable(error) from error
    return ContentResponse.model_validate(row)


@app.put(
    "/api/v1/admin/content/{content_id}",
    response_model=ContentResponse,
    tags=["administração de conteúdo"],
    dependencies=[Depends(require_admin)],
    responses={404: {"description": "Conteúdo não encontrado."}},
)
def update_content(content_id: uuid.UUID, content: ContentInput) -> ContentResponse:
    try:
        with get_connection() as connection:
            row = connection.execute(
                """
                UPDATE app_content
                SET title = %s, description = %s, category = %s, image_url = %s,
                    is_published = %s, updated_at = now()
                WHERE id = %s
                RETURNING id, title, description, category, image_url,
                          is_published, created_at, updated_at
                """,
                (
                    content.title,
                    content.description,
                    content.category,
                    content.image_url,
                    content.is_published,
                    content_id,
                ),
            ).fetchone()
    except psycopg.errors.UndefinedTable as error:
        raise _database_unavailable(error) from error
    if row is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Conteúdo não encontrado.",
        )
    return ContentResponse.model_validate(row)


@app.delete(
    "/api/v1/admin/content/{content_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    tags=["administração de conteúdo"],
    dependencies=[Depends(require_admin)],
    responses={404: {"description": "Conteúdo não encontrado."}},
)
def delete_content(content_id: uuid.UUID) -> Response:
    try:
        with get_connection() as connection:
            result = connection.execute(
                "DELETE FROM app_content WHERE id = %s",
                (content_id,),
            )
    except psycopg.errors.UndefinedTable as error:
        raise _database_unavailable(error) from error
    if result.rowcount == 0:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Conteúdo não encontrado.",
        )
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@app.get(
    "/api/v1/metrics/summary",
    response_model=MetricSummary,
    tags=["métricas"],
    dependencies=[Depends(require_admin)],
)
def metrics_summary(
    window_minutes: int = Query(default=60, ge=1, le=10080),
) -> MetricSummary:
    try:
        with get_connection() as connection:
            active_visitors = connection.execute(
                """
                SELECT count(*)::int AS total
                FROM visitor_session
                WHERE ended_at IS NULL AND expires_at > now()
                """
            ).fetchone()["total"]
            rows = connection.execute(
                """
                SELECT category, count(*)::int AS total
                FROM telemetry_event
                WHERE occurred_at >= now() - (%s * INTERVAL '1 minute')
                GROUP BY category
                ORDER BY category
                """,
                (window_minutes,),
            ).fetchall()
    except psycopg.errors.UndefinedTable as error:
        raise _database_unavailable(error) from error
    return MetricSummary(
        generated_at=datetime.now(timezone.utc),
        window_minutes=window_minutes,
        active_visitors=active_visitors,
        events_by_category={row["category"]: row["total"] for row in rows},
    )


@app.get(
    "/api/v1/metrics/dashboard",
    response_model=DashboardMetrics,
    tags=["métricas"],
    dependencies=[Depends(require_admin)],
)
def metrics_dashboard(
    window_days: int = Query(default=30, ge=1, le=90),
) -> DashboardMetrics:
    try:
        with get_connection() as connection:
            active_users = connection.execute(
                """
                SELECT count(*)::int AS total
                FROM visitor_session
                WHERE ended_at IS NULL AND expires_at > now()
                """
            ).fetchone()["total"]
            totals = connection.execute(
                """
                SELECT count(*)::int AS total_events,
                       (
                           SELECT count(*)::int
                           FROM visitor_session
                           WHERE started_at >= now() - (%s * INTERVAL '1 day')
                       ) AS unique_sessions,
                       count(*) FILTER (
                           WHERE category = 'presenca'
                       )::int AS presence_events,
                       count(*) FILTER (
                           WHERE category = 'sensor'
                       )::int AS sensor_readings
                FROM telemetry_event
                WHERE origin = 'app'
                  AND occurred_at >= now() - (%s * INTERVAL '1 day')
                """,
                (window_days, window_days),
            ).fetchone()
            recent_rows = connection.execute(
                """
                SELECT category,
                       occurred_at,
                       NULLIF(payload ->> 'tela', '') AS screen,
                       CASE WHEN category = 'sensor' THEN payload END
                           AS sensor_data
                FROM telemetry_event
                WHERE origin = 'app'
                ORDER BY occurred_at DESC
                LIMIT 8
                """
            ).fetchall()
            screen_rows = connection.execute(
                """
                SELECT payload ->> 'tela' AS screen,
                       count(*)::int AS access_count
                FROM telemetry_event
                WHERE origin = 'app'
                  AND category = 'interacao'
                  AND occurred_at >= now() - (%s * INTERVAL '1 day')
                  AND NULLIF(payload ->> 'tela', '') IS NOT NULL
                GROUP BY payload ->> 'tela'
                ORDER BY access_count DESC, screen
                LIMIT 4
                """,
                (window_days,),
            ).fetchall()
    except psycopg.errors.UndefinedTable as error:
        raise _database_unavailable(error) from error

    return DashboardMetrics(
        generated_at=datetime.now(timezone.utc),
        window_days=window_days,
        active_users=active_users,
        total_events=totals["total_events"],
        unique_sessions=totals["unique_sessions"],
        presence_events=totals["presence_events"],
        sensor_readings=totals["sensor_readings"],
        recent_events=[
            DashboardRecentEvent.model_validate(row) for row in recent_rows
        ],
        top_screens=[DashboardScreen.model_validate(row) for row in screen_rows],
    )


@app.get(
    "/api/v1/metrics/content-ranking",
    response_model=list[RankingItem],
    tags=["métricas"],
    dependencies=[Depends(require_admin)],
)
def content_ranking(
    window_minutes: int = Query(default=60, ge=1, le=10080),
    limit: int = Query(default=10, ge=1, le=100),
) -> list[RankingItem]:
    try:
        with get_connection() as connection:
            rows = connection.execute(
                """
                SELECT payload ->> 'tela' AS content_name,
                       count(*)::int AS access_count
                FROM telemetry_event
                WHERE category = 'interacao'
                  AND occurred_at >= now() - (%s * INTERVAL '1 minute')
                  AND NULLIF(payload ->> 'tela', '') IS NOT NULL
                GROUP BY payload ->> 'tela'
                ORDER BY access_count DESC, content_name
                LIMIT %s
                """,
                (window_minutes, limit),
            ).fetchall()
    except psycopg.errors.UndefinedTable as error:
        raise _database_unavailable(error) from error
    return [RankingItem.model_validate(row) for row in rows]


@app.get("/api/v1/metrics/events-by-category", tags=["métricas"])
def events_by_category(
    window_minutes: int = Query(default=60, ge=1, le=10080),
    _: str = Depends(require_admin),
) -> dict[str, datetime | int | dict[str, int]]:
    try:
        with get_connection() as connection:
            rows = connection.execute(
                """
                SELECT category, count(*)::int AS total
                FROM telemetry_event
                WHERE occurred_at >= now() - (%s * INTERVAL '1 minute')
                GROUP BY category
                ORDER BY category
                """,
                (window_minutes,),
            ).fetchall()
    except psycopg.errors.UndefinedTable as error:
        raise _database_unavailable(error) from error
    return {
        "generated_at": datetime.now(timezone.utc),
        "window_minutes": window_minutes,
        "events_by_category": {row["category"]: row["total"] for row in rows},
    }


@app.get(
    "/api/v1/metrics/charts/{chart}",
    tags=["métricas"],
    dependencies=[Depends(require_admin)],
    response_class=Response,
    responses={
        200: {
            "description": "Gráfico PNG.",
            "content": {"image/png": {}},
        },
    },
)
def metric_chart(
    chart: MetricChart,
    window_days: int = Query(default=30, ge=1, le=90),
) -> Response:
    try:
        with get_connection() as connection:
            if chart == MetricChart.PLATFORMS:
                rows = connection.execute(
                    """
                    SELECT platform,
                           count(*)::int AS total
                    FROM visitor_session
                    WHERE started_at >= now() - (%s * INTERVAL '1 day')
                      AND NULLIF(platform, '') IS NOT NULL
                    GROUP BY platform
                    ORDER BY total DESC, platform
                    """,
                    (window_days,),
                ).fetchall()
            elif chart == MetricChart.ACTIVE_USERS:
                rows = connection.execute(
                    """
                    SELECT date_trunc('day', started_at) AS bucket,
                           count(*)::int AS value
                    FROM visitor_session
                    WHERE started_at >= now() - (%s * INTERVAL '1 day')
                    GROUP BY bucket
                    ORDER BY bucket
                    """,
                    (window_days,),
                ).fetchall()
            else:
                category = (
                    "presenca"
                    if chart == MetricChart.EVENT_PRESENCE
                    else "sensor"
                )
                rows = connection.execute(
                    """
                    SELECT date_trunc('day', occurred_at) AS bucket,
                           count(*)::int AS value
                    FROM telemetry_event
                    WHERE origin = 'app'
                      AND category = %s
                      AND occurred_at >= now() - (%s * INTERVAL '1 day')
                    GROUP BY bucket
                    ORDER BY bucket
                    """,
                    (category, window_days),
                ).fetchall()
    except psycopg.errors.UndefinedTable as error:
        raise _database_unavailable(error) from error

    return Response(
        content=render_metric_chart(chart, rows, window_days),
        media_type="image/png",
        headers={"Cache-Control": "private, no-store"},
    )


ANALYSIS_WINDOW = Query(
    default=int(JANELA_PADRAO.total_seconds() // 60), ge=1, le=60
)


def list_events_since(since: datetime) -> list[dict]:
    try:
        with get_connection() as connection:
            return connection.execute(
                """
                SELECT event_id, session_id, category, origin,
                       occurred_at AS timestamp, payload
                FROM telemetry_event
                WHERE occurred_at >= %s
                ORDER BY occurred_at
                """,
                (since,),
            ).fetchall()
    except psycopg.errors.UndefinedTable as error:
        raise _database_unavailable(error) from error


def _sigma_threshold() -> float:
    raw = os.getenv("ANALYSIS_SIGMA_THRESHOLD")
    if raw is None:
        return LIMIAR_DESVIOS_PADRAO
    try:
        value = float(raw)
    except ValueError:
        value = 0.0
    if not math.isfinite(value) or value <= 0:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="ANALYSIS_SIGMA_THRESHOLD deve ser um número positivo.",
        )
    return value


def _analysis(window_minutes: int) -> dict:
    now = datetime.now(timezone.utc)
    window = timedelta(minutes=window_minutes)
    return gerar_metricas(
        list_events_since(now - window),
        agora=now,
        janela=window,
        limiar_desvios=_sigma_threshold(),
    )


@app.get("/api/v1/course/curriculum", tags=["catálogo"])
def course_curriculum() -> list[dict]:
    return CURRICULO_DSM


@app.get("/api/v1/events", tags=["catálogo"])
def published_events(
    category: Literal["EVENTO", "PRAZO", "PROCESSO_SELETIVO"] | None = None,
) -> list[dict]:
    return [
        event
        for event in EVENTOS_PUBLICADOS
        if category is None or event["category"] == category
    ]


@app.get(
    "/api/v1/metrics/analysis",
    tags=["métricas"],
    dependencies=[Depends(require_admin)],
)
def metrics_analysis(window_minutes: int = ANALYSIS_WINDOW) -> dict:
    return _analysis(window_minutes)


@app.websocket("/api/v1/ws/metrics")
async def metrics_websocket(
    websocket: WebSocket, token: str = "", window_minutes: int = 5
) -> None:
    header = websocket.headers.get("authorization", "")
    if header.lower().startswith("bearer "):
        token = header[7:]
    try:
        verify_access_token(token)
    except (ValueError, HTTPException):
        await websocket.close(code=1008, reason="Token inválido")
        return
    if not 1 <= window_minutes <= 60:
        await websocket.close(code=1008, reason="Janela fora do limite")
        return

    await websocket.accept()
    try:
        while True:
            result = await asyncio.to_thread(_analysis, window_minutes)
            await websocket.send_json(result, mode="text")
            await asyncio.sleep(1)
    except WebSocketDisconnect:
        return
