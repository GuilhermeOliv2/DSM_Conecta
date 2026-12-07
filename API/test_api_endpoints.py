"""Teste de fumaça HTTP para as rotas implementadas em API/main.py.

Execute a partir da raiz do repositório com a API e o PostgreSQL ativos:

    $env:API_ADMIN_USERNAME = "seu_usuario"
    $env:API_ADMIN_PASSWORD = "sua_senha"
    $env:JWT_SECRET = "chave_secreta_com_pelo_menos_32_bytes"
    python API/test_api_endpoints.py

O teste cria um único conteúdo temporário e tenta removê-lo ao terminar.
"""

import json
import os
import sys
import urllib.error
import urllib.request
import uuid


API_PORT = int(os.getenv("API_PORT", "8000"))
BASE_URL = os.getenv("API_BASE_URL", f"http://127.0.0.1:{API_PORT}").rstrip("/")
TIMEOUT_SECONDS = 10


class ApiCheckError(Exception):
    """Indica que uma rota não retornou o status ou formato esperado."""


def request(method, path, *, body=None, token=None):
    """Envia uma requisição HTTP e devolve status e corpo JSON."""
    data = None
    headers = {"Accept": "application/json"}
    if body is not None:
        data = json.dumps(body).encode("utf-8")
        headers["Content-Type"] = "application/json"
    if token:
        headers["Authorization"] = f"Bearer {token}"

    http_request = urllib.request.Request(
        f"{BASE_URL}{path}",
        data=data,
        headers=headers,
        method=method,
    )
    try:
        with urllib.request.urlopen(
            http_request, timeout=TIMEOUT_SECONDS
        ) as response:
            status_code = response.status
            response_body = response.read()
    except urllib.error.HTTPError as error:
        status_code = error.code
        response_body = error.read()

    if not response_body:
        return status_code, None
    try:
        return status_code, json.loads(response_body.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as error:
        raise ApiCheckError(
            f"{method} {path} retornou corpo que não é JSON válido."
        ) from error


def expect_status(method, path, expected_status, *, body=None, token=None):
    """Verifica o status HTTP esperado e informa o resultado da checagem."""
    actual_status, response_body = request(
        method, path, body=body, token=token
    )
    if actual_status != expected_status:
        raise ApiCheckError(
            f"{method} {path}: esperado HTTP {expected_status}, "
            f"recebido HTTP {actual_status}; resposta={response_body!r}"
        )
    print(f"[OK] {method} {path} -> HTTP {actual_status}")
    return response_body


def check_health():
    """API de sistema: valida o health check público."""
    result = expect_status("GET", "/health", 200)
    if result != {"status": "ok"}:
        raise ApiCheckError(f"Resposta inesperada de /health: {result!r}")


def check_openapi():
    """API de documentação: verifica o contrato gerado pelo FastAPI."""
    result = expect_status("GET", "/openapi.json", 200)
    paths = result.get("paths", {})
    expected_paths = {
        "/api/v1/auth/token",
        "/api/v1/content",
        "/api/v1/content/{content_id}",
        "/api/v1/admin/content",
        "/api/v1/admin/content/{content_id}",
        "/api/v1/metrics/summary",
        "/api/v1/metrics/events-by-category",
        "/api/v1/metrics/content-ranking",
    }
    missing_paths = expected_paths.difference(paths)
    if missing_paths:
        raise ApiCheckError(
            "OpenAPI não lista estas rotas: " + ", ".join(sorted(missing_paths))
        )
    if result.get("openapi", "").split(".", maxsplit=1)[0] != "3":
        raise ApiCheckError("A especificação retornada não é OpenAPI 3.")
    print("[OK] OpenAPI lista todas as rotas REST implementadas.")


def check_login(username, password):
    """API de autenticação: verifica login válido e credenciais inválidas."""
    token_result = expect_status(
        "POST",
        "/api/v1/auth/token",
        200,
        body={"username": username, "password": password},
    )
    token = token_result.get("access_token")
    if not token or token_result.get("token_type") != "bearer":
        raise ApiCheckError("A resposta de login não contém um token Bearer.")
    if not isinstance(token_result.get("expires_in"), int):
        raise ApiCheckError("A resposta de login não contém expires_in inteiro.")

    expect_status(
        "POST",
        "/api/v1/auth/token",
        401,
        body={"username": username, "password": "senha-incorreta"},
    )
    return token


def check_public_content():
    """API pública de conteúdo: verifica listagem e validação de UUID."""
    result = expect_status("GET", "/api/v1/content", 200)
    if not isinstance(result, list):
        raise ApiCheckError("GET /api/v1/content deveria retornar uma lista.")

    expect_status("GET", "/api/v1/content/uuid-invalido", 422)
    print("[OK] Resposta de listagem de conteúdo tem formato de lista.")


def check_admin_authentication(token):
    """APIs administrativas/métricas: verificam a proteção por Bearer."""
    content = {
        "title": "Teste de autenticação da API",
        "description": "Requisição sem credencial não deve criar conteúdo.",
        "category": "teste",
        "is_published": False,
    }
    expect_status("POST", "/api/v1/admin/content", 401, body=content)
    expect_status("GET", "/api/v1/metrics/summary", 401)
    expect_status(
        "GET",
        "/api/v1/metrics/summary",
        401,
        token="token-invalido",
    )
    print("[OK] Token Bearer válido foi emitido para testes autenticados.")
    return token


def check_content_crud(token):
    """API administrativa de conteúdo: exercita criação, leitura, edição e remoção."""
    unique_id = uuid.uuid4().hex[:8]
    original_content = {
        "title": f"Teste API {unique_id}",
        "description": "Conteúdo temporário para validar as rotas CRUD.",
        "category": "teste",
        "image_url": None,
        "is_published": True,
    }
    created_id = None

    try:
        created = expect_status(
            "POST",
            "/api/v1/admin/content",
            201,
            body=original_content,
            token=token,
        )
        created_id = created.get("id")
        if not created_id or created.get("title") != original_content["title"]:
            raise ApiCheckError("POST de conteúdo retornou campos inesperados.")

        detail = expect_status(
            "GET", f"/api/v1/content/{created_id}", 200
        )
        if detail.get("id") != created_id:
            raise ApiCheckError("GET de conteúdo retornou outro identificador.")

        updated_content = {
            **original_content,
            "title": f"Teste API atualizado {unique_id}",
        }
        updated = expect_status(
            "PUT",
            f"/api/v1/admin/content/{created_id}",
            200,
            body=updated_content,
            token=token,
        )
        if updated.get("title") != updated_content["title"]:
            raise ApiCheckError("PUT não retornou o título atualizado.")

        expect_status(
            "DELETE",
            f"/api/v1/admin/content/{created_id}",
            204,
            token=token,
        )
        created_id = None
        expect_status("GET", f"/api/v1/content/{created['id']}", 404)
        missing_id = uuid.uuid4()
        expect_status(
            "PUT",
            f"/api/v1/admin/content/{missing_id}",
            404,
            body=original_content,
            token=token,
        )
        expect_status(
            "DELETE",
            f"/api/v1/admin/content/{missing_id}",
            404,
            token=token,
        )
    finally:
        # Limpeza defensiva para não deixar registros de teste no banco.
        if created_id:
            request(
                "DELETE",
                f"/api/v1/admin/content/{created_id}",
                token=token,
            )


def check_metrics(token):
    """APIs de métricas: verifica filtros válidos, limites e formatos de saída."""
    summary = expect_status(
        "GET", "/api/v1/metrics/summary?window_minutes=60", 200, token=token
    )
    if not isinstance(summary.get("active_visitors"), int):
        raise ApiCheckError("Resumo não retornou active_visitors inteiro.")
    if not isinstance(summary.get("events_by_category"), dict):
        raise ApiCheckError("Resumo não retornou events_by_category como objeto.")
    if summary.get("window_minutes") != 60:
        raise ApiCheckError("Resumo não refletiu a janela solicitada.")

    expect_status(
        "GET", "/api/v1/metrics/summary?window_minutes=0", 422, token=token
    )

    grouped = expect_status(
        "GET",
        "/api/v1/metrics/events-by-category?window_minutes=60",
        200,
        token=token,
    )
    if not isinstance(grouped.get("events_by_category"), dict):
        raise ApiCheckError(
            "Eventos por categoria não retornou events_by_category como objeto."
        )

    ranking = expect_status(
        "GET",
        "/api/v1/metrics/content-ranking?window_minutes=60&limit=10",
        200,
        token=token,
    )
    if not isinstance(ranking, list):
        raise ApiCheckError("Ranking deveria retornar uma lista.")
    for item in ranking:
        if not isinstance(item.get("content_name"), str):
            raise ApiCheckError("Item do ranking sem content_name textual.")
        if not isinstance(item.get("access_count"), int):
            raise ApiCheckError("Item do ranking sem access_count inteiro.")

    expect_status(
        "GET", "/api/v1/metrics/content-ranking?limit=0", 422, token=token
    )


def main():
    """Executa as verificações HTTP na sequência necessária."""
    username = os.getenv("API_ADMIN_USERNAME")
    password = os.getenv("API_ADMIN_PASSWORD")
    if not username or not password:
        print(
            "Configure API_ADMIN_USERNAME e API_ADMIN_PASSWORD no ambiente. "
            "A API também precisa estar ativa e conectada ao banco.",
            file=sys.stderr,
        )
        return 2

    print(f"Testando API em {BASE_URL}")
    try:
        check_health()
        check_openapi()
        token = check_login(username, password)
        check_public_content()
        check_admin_authentication(token)
        check_content_crud(token)
        check_metrics(token)
    except (ApiCheckError, urllib.error.URLError, TimeoutError) as error:
        print(f"[FALHA] {error}", file=sys.stderr)
        return 1

    print("Todos os testes de entrada e saída da API passaram.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
