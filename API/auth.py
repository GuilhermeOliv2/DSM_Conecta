import hmac
import os
import time

import jwt
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from jwt.exceptions import InvalidTokenError

bearer_scheme = HTTPBearer(auto_error=False)


def _auth_settings() -> tuple[str, str, str, int]:
    username = os.getenv("API_ADMIN_USERNAME", "")
    password = os.getenv("API_ADMIN_PASSWORD", "")
    secret = os.getenv("JWT_SECRET", "")
    raw_expiry = os.getenv("JWT_EXPIRE_MINUTES", "60")

    if not username or not password or not secret:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Autenticação não configurada no ambiente da API.",
        )
    if len(secret.encode("utf-8")) < 32:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="JWT_SECRET deve conter pelo menos 32 bytes.",
        )
    try:
        expiry_minutes = int(raw_expiry)
    except ValueError as error:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="JWT_EXPIRE_MINUTES deve ser um inteiro positivo.",
        ) from error
    if expiry_minutes < 1:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="JWT_EXPIRE_MINUTES deve ser um inteiro positivo.",
        )

    return username, password, secret, expiry_minutes


def issue_access_token(username: str) -> tuple[str, int]:
    configured_username, _, secret, expiry_minutes = _auth_settings()
    if not hmac.compare_digest(
        username.encode("utf-8"), configured_username.encode("utf-8")
    ):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Credenciais inválidas.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    now = int(time.time())
    token = jwt.encode(
        {
            "sub": username,
            "iat": now,
            "exp": now + expiry_minutes * 60,
            "iss": "dsm-conecta-api",
        },
        secret,
        algorithm="HS256",
    )
    return token, expiry_minutes * 60


def verify_access_token(token: str) -> str:
    _, _, secret, _ = _auth_settings()
    try:
        payload = jwt.decode(
            token,
            secret,
            algorithms=["HS256"],
            issuer="dsm-conecta-api",
            options={"require": ["exp", "iss", "sub"]},
        )
    except InvalidTokenError as error:
        raise ValueError("Token JWT expirado ou inválido.") from error
    username = payload.get("sub")
    if not isinstance(username, str):
        raise ValueError("Token JWT inválido.")
    return username


def require_admin(
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
) -> str:
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token Bearer obrigatório.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    try:
        username = verify_access_token(credentials.credentials)
        configured_username, _, _, _ = _auth_settings()
    except ValueError as error:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=str(error),
            headers={"WWW-Authenticate": "Bearer"},
        ) from error

    if not hmac.compare_digest(
        username.encode("utf-8"), configured_username.encode("utf-8")
    ):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Token sem permissão administrativa.",
        )
    return username
