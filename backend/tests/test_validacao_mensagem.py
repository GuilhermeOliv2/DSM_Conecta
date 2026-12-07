import json

import pytest
from ingestor.validador_mensagens import MensagemInvalida, validar_mensagem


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


def test_mensagem_valida_e_aceita():
    texto = json.dumps(mensagem_valida())

    resultado = validar_mensagem(texto)

    assert resultado["event_id"] == "9b1deb4d-3b7d-4bad-9bdd-2b0d7b3dcb6d"


def test_json_malformado_e_rejeitado():
    with pytest.raises(MensagemInvalida):
        validar_mensagem("{isso nao e json")


def test_mensagem_sem_event_id_e_rejeitada():
    msg = mensagem_valida()
    del msg["event_id"]

    with pytest.raises(MensagemInvalida):
        validar_mensagem(json.dumps(msg))


def test_mensagem_duplicada_e_descartada():
    texto = json.dumps(mensagem_valida())
    mensagens_processadas = set()

    primeira_msg = validar_mensagem(texto, mensagens_processadas)
    segunda_msg = validar_mensagem(texto, mensagens_processadas)

    assert primeira_msg["event_id"] in mensagens_processadas
    assert segunda_msg is None


def test_mensagem_invalida_e_registrada_em_log(caplog):
    with caplog.at_level("WARNING"), pytest.raises(MensagemInvalida):
        validar_mensagem("{isso nao e json")

    assert "Mensagem inválida descartada: JSON malformado" in caplog.text


def test_mensagem_com_estrutura_json_inadequada_e_rejeitada():
    with pytest.raises(MensagemInvalida):
        validar_mensagem(json.dumps(["mensagem", "inadequada"]))


def test_versao_do_esquema_invalida_e_rejeitada():
    msg = mensagem_valida()
    msg["schema_version"] = "2.0"

    with pytest.raises(MensagemInvalida):
        validar_mensagem(json.dumps(msg))


@pytest.mark.parametrize(
    ("campo", "valor"),
    [
        ("event_id", 123),
        ("session_id", 123),
        ("category", 123),
        ("origin", 123),
        ("timestamp", 123),
        ("schema_version", 1.0),
        ("payload", "não é objeto"),
    ],
)
def test_tipo_de_campo_invalido_e_rejeitado(campo, valor):
    msg = mensagem_valida()
    msg[campo] = valor

    with pytest.raises(MensagemInvalida):
        validar_mensagem(json.dumps(msg))


def test_topico_mqtt_valido_e_aceito():
    msg = mensagem_valida()
    topico = f"dsm/prod/{msg['origin']}/{msg['category']}/tela"

    resultado = validar_mensagem(json.dumps(msg), topico=topico)

    assert resultado["event_id"] == msg["event_id"]


@pytest.mark.parametrize(
    "topico",
    [
        "outro-topico",
        "telemetria/app/interacao",
        "dsm/prod/app/interacao",
        "dsm//app/interacao/tela",
        "dsm/prod/app/interacao/",
        "dsm/prod/totem/interacao/tela",
        "dsm/prod/app/quiz/tela",
    ],
)
def test_topico_mqtt_invalido_e_rejeitado(topico):
    with pytest.raises(MensagemInvalida):
        validar_mensagem(json.dumps(mensagem_valida()), topico=topico)


@pytest.mark.parametrize(
    "timestamp",
    [
        "banana",
        "",
        "2026-13-45T10:00:00Z",
        "2026-09-25T10:00:00",
    ],
)
def test_timestamp_invalido_e_rejeitado(timestamp):
    msg = mensagem_valida()
    msg["timestamp"] = timestamp

    with pytest.raises(MensagemInvalida):
        validar_mensagem(json.dumps(msg))


def test_timestamp_com_fuso_horario_e_aceito():
    msg = mensagem_valida()
    msg["timestamp"] = "2026-09-25T07:00:00-03:00"

    resultado = validar_mensagem(json.dumps(msg))

    assert resultado["timestamp"] == "2026-09-25T07:00:00-03:00"


@pytest.mark.parametrize("origem", ["app", "totem"])
def test_origem_permitida_e_aceita(origem):
    msg = mensagem_valida()
    msg["origin"] = origem

    resultado = validar_mensagem(json.dumps(msg))

    assert resultado["origin"] == origem


@pytest.mark.parametrize("origem", ["banana", "App", ""])
def test_origem_nao_permitida_e_rejeitada(origem):
    msg = mensagem_valida()
    msg["origin"] = origem

    with pytest.raises(MensagemInvalida):
        validar_mensagem(json.dumps(msg))


@pytest.mark.parametrize("categoria", ["interacao", "quiz", "presenca", "sensor"])
def test_categoria_permitida_e_aceita(categoria):
    msg = mensagem_valida()
    msg["category"] = categoria
    if categoria == "sensor":
        msg["payload"] = {"latitude": -23.65, "longitude": -46.73, "accuracy": 12.5}

    resultado = validar_mensagem(json.dumps(msg))

    assert resultado["category"] == categoria


def mensagem_sensor_do_app(**campos_localizacao):
    msg = mensagem_valida()
    msg["category"] = "sensor"
    msg["payload"] = {
        "latitude": -23.65,
        "longitude": -46.73,
        "accuracy": 12.5,
    }
    msg["payload"].update(campos_localizacao)
    return msg


def test_sensor_do_app_com_localizacao_completa_e_aceito():
    resultado = validar_mensagem(json.dumps(mensagem_sensor_do_app()))

    assert resultado["payload"]["latitude"] == -23.65


@pytest.mark.parametrize("campo", ["latitude", "longitude", "accuracy"])
def test_sensor_do_app_sem_campo_de_localizacao_e_rejeitado(campo):
    msg = mensagem_sensor_do_app()
    del msg["payload"][campo]

    with pytest.raises(MensagemInvalida):
        validar_mensagem(json.dumps(msg))


@pytest.mark.parametrize(
    "campos",
    [
        {"latitude": 91},
        {"latitude": -90.5},
        {"longitude": 181},
        {"longitude": -180.1},
        {"accuracy": -1},
        {"latitude": "-23.65"},
        {"longitude": True},
    ],
)
def test_sensor_do_app_com_localizacao_fora_do_limite_ou_do_tipo_e_rejeitado(campos):
    msg = mensagem_sensor_do_app(**campos)

    with pytest.raises(MensagemInvalida):
        validar_mensagem(json.dumps(msg))


def test_sensor_do_totem_nao_exige_localizacao():
    msg = mensagem_valida()
    msg["category"] = "sensor"
    msg["origin"] = "totem"
    msg["payload"] = {"pessoas": 3}

    resultado = validar_mensagem(json.dumps(msg))

    assert resultado["origin"] == "totem"


@pytest.mark.parametrize("categoria", ["interacao", "quiz", "presenca"])
def test_localizacao_fora_do_sensor_do_app_e_rejeitada(categoria):
    msg = mensagem_sensor_do_app()
    msg["category"] = categoria

    with pytest.raises(MensagemInvalida):
        validar_mensagem(json.dumps(msg))


def test_localizacao_no_totem_e_rejeitada():
    msg = mensagem_sensor_do_app()
    msg["origin"] = "totem"

    with pytest.raises(MensagemInvalida):
        validar_mensagem(json.dumps(msg))


@pytest.mark.parametrize("categoria", ["banana", "Quiz", ""])
def test_categoria_nao_permitida_e_rejeitada(categoria):
    msg = mensagem_valida()
    msg["category"] = categoria

    with pytest.raises(MensagemInvalida):
        validar_mensagem(json.dumps(msg))


def test_mensagem_valida_e_persistida():
    msg = mensagem_valida()
    persistencia = []

    validar_mensagem(json.dumps(msg), persistencia=persistencia)

    assert persistencia == [msg]
