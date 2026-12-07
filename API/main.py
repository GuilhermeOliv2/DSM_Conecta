import hmac
import logging
import os
import uuid
from contextlib import asynccontextmanager
from datetime import datetime, timezone

import psycopg
from fastapi import (
    Depends,
    FastAPI,
    HTTPException,
    Query,
    Response,
    status,
)
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, ConfigDict, Field

from API.auth import issue_access_token, require_admin
from API.database import create_schema, get_connection

logger = logging.getLogger(__name__)

LOCAL_ORIGINS = r"https?://(localhost|127\.0\.0\.1)(:\d+)?"


def configure_cors(application: FastAPI) -> None:
    origins = os.getenv("API_CORS_ORIGINS", "")
    application.add_middleware(
        CORSMiddleware,
        allow_origins=[item.strip() for item in origins.split(",") if item.strip()],
        allow_origin_regex=LOCAL_ORIGINS,
        allow_methods=["GET", "POST", "PUT", "DELETE"],
        allow_headers=["Authorization", "Content-Type"],
    )


@asynccontextmanager
async def lifespan(_: FastAPI):
    create_schema()
    yield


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


class TokenRequest(BaseModel):
    username: str = Field(min_length=1, max_length=128)
    password: str = Field(min_length=1, max_length=256)


class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    expires_in: int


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


class RankingItem(BaseModel):
    content_name: str
    access_count: int


def _database_unavailable(error: psycopg.errors.UndefinedTable) -> HTTPException:
    logger.error("Tabela necessária para a API não existe: %s", error)
    return HTTPException(
        status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
        detail="Estrutura do banco incompleta; aplique as migrações indicadas em API/README.md.",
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
