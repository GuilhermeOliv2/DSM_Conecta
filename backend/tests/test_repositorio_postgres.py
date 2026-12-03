import asyncio
import sys
from types import SimpleNamespace
from unittest.mock import MagicMock

from ingestor.repositorio_postgres import RepositorioPostgres


def preparar_conexao(monkeypatch, rowcount=1, linhas=()):
    conectar = MagicMock()
    conexao = MagicMock()
    cursor = MagicMock()
    conectar.return_value = conexao
    conexao.__enter__.return_value = conexao
    conexao.cursor.return_value = cursor
    cursor.__enter__.return_value = cursor
    cursor.rowcount = rowcount
    cursor.fetchall.return_value = linhas
    pool_falso = MagicMock()
    pool_falso.getconn.return_value = conexao
    RepositorioPostgres._pool = pool_falso
    monkeypatch.setitem(
        sys.modules, "psycopg2", SimpleNamespace(connect=conectar)
    )
    return conectar, cursor


def test_salvar_usa_id_para_impedir_duplicatas(monkeypatch):
    conectar, cursor = preparar_conexao(monkeypatch)
    monkeypatch.setenv("POSTGRES_DB", "dsm")
    monkeypatch.setenv("POSTGRES_USER", "usuario")
    monkeypatch.setenv("POSTGRES_PASSWORD", "senha")
    evento = {
        "event_id": "evt-1",
        "session_id": "sess-1",
        "category": "interacao",
        "origin": "app",
        "timestamp": "2026-01-01T12:00:00Z",
        "schema_version": "1.0",
        "payload": {"tela": "curso"},
    }

    gravou = asyncio.run(RepositorioPostgres().salvar(evento))

    assert gravou is True
    assert "ON CONFLICT (event_id) DO NOTHING" in cursor.execute.call_args.args[0]
    assert RepositorioPostgres._pool.getconn.called
    assert cursor.execute.call_args.args[1][-1] == '{"tela": "curso"}'


def test_salvar_retorna_false_quando_evento_ja_existe(monkeypatch):
    _, cursor = preparar_conexao(monkeypatch, rowcount=0)
    monkeypatch.setenv("POSTGRES_DB", "dsm")
    monkeypatch.setenv("POSTGRES_USER", "usuario")
    monkeypatch.setenv("POSTGRES_PASSWORD", "senha")

    gravou = asyncio.run(
        RepositorioPostgres().salvar(
            {
                "event_id": "evt-1",
                "session_id": "sess-1",
                "category": "interacao",
                "origin": "app",
                "timestamp": "2026-01-01T12:00:00Z",
                "schema_version": "1.0",
                "payload": {},
            }
        )
    )

    assert gravou is False
