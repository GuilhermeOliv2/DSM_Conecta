import asyncio
import json
from datetime import datetime, timezone

from ingestor.repositorio_postgres import (
    SQL_INSERIR_EVENTO,
    SQL_LISTAR_CONTEUDO,
    SQL_LISTAR_DESDE,
    RepositorioPostgres,
    evento_para_linha,
)

TOPICO = "dsm/prod/app/interacao/tela"


def mensagem_valida():
    return {
        "event_id": "9b1deb4d-3b7d-4bad-9bdd-2b0d7b3dcb6d",
        "session_id": "sess_a8b9c7",
        "category": "interacao",
        "origin": "app",
        "timestamp": "2026-09-25T10:00:00Z",
        "schema_version": "1.0",
        "payload": {"tela": "matriz_curricular"},
    }


class PoolFalso:
    def __init__(self, resposta):
        self.resposta = resposta
        self.chamadas = []

    async def fetchval(self, sql, *argumentos):
        self.chamadas.append((sql, argumentos))
        return self.resposta


def test_linha_segue_a_ordem_das_colunas_do_insert():
    linha = evento_para_linha(mensagem_valida(), TOPICO)

    assert linha[:6] == (
        "9b1deb4d-3b7d-4bad-9bdd-2b0d7b3dcb6d",
        "sess_a8b9c7",
        "interacao",
        "app",
        TOPICO,
        "1.0",
    )


def mensagem_sensor_do_app():
    msg = mensagem_valida()
    msg["category"] = "sensor"
    msg["payload"] = {"latitude": -23.65, "longitude": -46.73, "accuracy": 12.5}
    return msg


def test_linha_tem_onze_colunas_com_localizacao_vazia_fora_do_sensor_do_app():
    linha = evento_para_linha(mensagem_valida(), TOPICO)

    assert len(linha) == 11
    assert linha[8:] == (None, None, None)


def test_sensor_do_app_leva_latitude_longitude_e_precisao_para_as_colunas():
    linha = evento_para_linha(mensagem_sensor_do_app(), "dsm/prod/app/sensor/gps")

    assert linha[8:] == (-23.65, -46.73, 12.5)


def test_sensor_do_totem_nao_preenche_localizacao():
    msg = mensagem_valida()
    msg["category"] = "sensor"
    msg["origin"] = "totem"
    msg["payload"] = {"pessoas": 3}

    linha = evento_para_linha(msg, "dsm/prod/totem/sensor/contagem")

    assert linha[8:] == (None, None, None)


def test_insert_tem_as_tres_colunas_de_localizacao_e_onze_parametros():
    assert "location_latitude" in SQL_INSERIR_EVENTO
    assert "location_longitude" in SQL_INSERIR_EVENTO
    assert "location_accuracy" in SQL_INSERIR_EVENTO
    assert "$11" in SQL_INSERIR_EVENTO
    assert "$12" not in SQL_INSERIR_EVENTO


def test_timestamp_com_z_vira_data_hora_em_utc():
    linha = evento_para_linha(mensagem_valida(), TOPICO)

    assert linha[6] == datetime(2026, 9, 25, 10, 0, tzinfo=timezone.utc)


def test_timestamp_com_fuso_vira_o_mesmo_instante():
    msg = mensagem_valida()
    msg["timestamp"] = "2026-09-25T07:00:00-03:00"

    linha = evento_para_linha(msg, TOPICO)

    assert linha[6] == datetime(2026, 9, 25, 10, 0, tzinfo=timezone.utc)
    assert linha[6].utcoffset() is not None


def test_payload_vira_texto_json():
    linha = evento_para_linha(mensagem_valida(), TOPICO)

    assert isinstance(linha[7], str)
    assert json.loads(linha[7]) == {"tela": "matriz_curricular"}


def test_salvar_devolve_true_quando_o_banco_inseriu():
    repo = RepositorioPostgres(PoolFalso(resposta="9b1deb4d"))

    gravou = asyncio.run(repo.salvar(mensagem_valida(), TOPICO))

    assert gravou is True


def test_salvar_devolve_false_quando_o_banco_recusou_a_repetida():
    repo = RepositorioPostgres(PoolFalso(resposta=None))

    gravou = asyncio.run(repo.salvar(mensagem_valida(), TOPICO))

    assert gravou is False


def test_salvar_envia_a_linha_ao_banco():
    pool = PoolFalso(resposta="9b1deb4d")
    repo = RepositorioPostgres(pool)

    asyncio.run(repo.salvar(mensagem_valida(), TOPICO))

    assert pool.chamadas[0][1] == evento_para_linha(mensagem_valida(), TOPICO)


def test_insert_deixa_o_banco_barrar_a_repetida():
    pool = PoolFalso(resposta="9b1deb4d")
    repo = RepositorioPostgres(pool)

    asyncio.run(repo.salvar(mensagem_valida(), TOPICO))

    sql = " ".join(pool.chamadas[0][0].split()).upper()
    assert "INSERT INTO TELEMETRY_EVENT" in sql
    assert "ON CONFLICT (EVENT_ID, OCCURRED_AT) DO NOTHING" in sql
    assert "RETURNING EVENT_ID" in sql


def test_listar_desde_decodifica_payload_json():
    instante = datetime(2026, 9, 25, 10, 0, tzinfo=timezone.utc)

    class PoolConsulta:
        async def fetch(self, sql, desde):
            assert sql == SQL_LISTAR_DESDE
            assert desde == instante
            return [
                {
                    "event_id": "evt-1",
                    "session_id": "sess-1",
                    "category": "interacao",
                    "origin": "app",
                    "occurred_at": instante,
                    "payload": '{"tela": "matriz"}',
                }
            ]

    repo = RepositorioPostgres(PoolConsulta())

    eventos = asyncio.run(repo.listar_desde(instante))

    assert eventos == [
        {
            "event_id": "evt-1",
            "session_id": "sess-1",
            "category": "interacao",
            "origin": "app",
            "timestamp": instante,
            "payload": {"tela": "matriz"},
        }
    ]


def test_listar_conteudo_devolve_registros_como_dicionarios():
    class PoolConteudo:
        async def fetch(self, sql):
            assert sql == SQL_LISTAR_CONTEUDO
            return [
                {
                    "id": "item-1",
                    "title": "Conheça o curso",
                    "description": "Descrição do curso.",
                    "category": "curso",
                    "image_url": None,
                }
            ]

    repo = RepositorioPostgres(PoolConteudo())

    itens = asyncio.run(repo.listar_conteudo())

    assert itens == [
        {
            "id": "item-1",
            "title": "Conheça o curso",
            "description": "Descrição do curso.",
            "category": "curso",
            "image_url": None,
        }
    ]
