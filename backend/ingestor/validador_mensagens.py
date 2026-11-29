import json
import logging
from datetime import datetime

logger = logging.getLogger(__name__)
VERSAO_ESQUEMA_SUPORTADA = "1.0"
ORIGENS_PERMITIDAS = ("app", "totem")
CATEGORIAS_PERMITIDAS = ("interacao", "quiz", "presenca", "sensor")

CAMPOS_LOCALIZACAO = ("latitude", "longitude", "accuracy")
LIMITES_LOCALIZACAO = {
    "latitude": (-90, 90),
    "longitude": (-180, 180),
    "accuracy": (0, float("inf")),
}

CAMPOS_OBRIGATORIOS = (
    "event_id",
    "session_id",
    "category",
    "origin",
    "timestamp",
    "schema_version",
    "payload",
)


class MensagemInvalida(Exception):
    pass


def validar_mensagem(
    texto,
    mensagens_processadas=None,
    logger_=logger,
    *,
    topico=None,
    persistencia=None,
):
    try:
        mensagem = json.loads(texto)
    except json.JSONDecodeError as erro:
        return _registrar_mensagem_invalida(
            "JSON malformado", logger_, erro
        )

    if not isinstance(mensagem, dict):
        return _registrar_mensagem_invalida(
            "Estrutura inválida: a mensagem deve ser um objeto JSON",
            logger_,
        )

    for campo in CAMPOS_OBRIGATORIOS:
        if campo not in mensagem:
            return _registrar_mensagem_invalida(
                f"Campo obrigatório ausente: {campo}", logger_
            )

    if mensagem["schema_version"] != VERSAO_ESQUEMA_SUPORTADA:
        return _registrar_mensagem_invalida(
            f"Versão do esquema não suportada: {mensagem['schema_version']}",
            logger_,
        )

    tipos_esperados = {
        "event_id": str,
        "session_id": str,
        "category": str,
        "origin": str,
        "timestamp": str,
        "schema_version": str,
        "payload": dict,
    }
    for campo, tipo in tipos_esperados.items():
        if not isinstance(mensagem[campo], tipo):
            return _registrar_mensagem_invalida(
                f"Tipo inválido para o campo: {campo}", logger_
            )

    if mensagem["origin"] not in ORIGENS_PERMITIDAS:
        return _registrar_mensagem_invalida(
            f"Origem não permitida: {mensagem['origin']}", logger_
        )

    if mensagem["category"] not in CATEGORIAS_PERMITIDAS:
        return _registrar_mensagem_invalida(
            f"Categoria não permitida: {mensagem['category']}", logger_
        )

    if not _timestamp_valido(mensagem["timestamp"]):
        return _registrar_mensagem_invalida(
            f"Timestamp inválido: {mensagem['timestamp']}", logger_
        )

    erro_localizacao = _erro_de_localizacao(mensagem)
    if erro_localizacao:
        return _registrar_mensagem_invalida(erro_localizacao, logger_)

    if topico is not None and not _topico_valido(topico, mensagem):
        return _registrar_mensagem_invalida(
            f"Tópico MQTT inválido: {topico}", logger_
        )

    if mensagens_processadas is not None:
        event_id = mensagem["event_id"]
        if event_id in mensagens_processadas:
            logger_.info("Mensagem duplicada descartada: %s", event_id)
            return None
        mensagens_processadas.add(event_id)

    if persistencia is not None:
        persistencia.append(mensagem)

    return mensagem


def exige_localizacao(mensagem):
    return mensagem["category"] == "sensor" and mensagem["origin"] == "app"


def _numero(valor):
    return isinstance(valor, (int, float)) and not isinstance(valor, bool)


def _erro_de_localizacao(mensagem):
    payload = mensagem["payload"]
    presentes = [campo for campo in CAMPOS_LOCALIZACAO if campo in payload]

    if not exige_localizacao(mensagem):
        if presentes:
            return "Localização só é aceita em sensor do app"
        return None

    for campo in CAMPOS_LOCALIZACAO:
        if campo not in payload:
            return f"Localização incompleta: falta {campo}"
        if not _numero(payload[campo]):
            return f"Localização inválida: {campo} deve ser numérico"

    for campo, (minimo, maximo) in LIMITES_LOCALIZACAO.items():
        if not minimo <= payload[campo] <= maximo:
            return f"Localização fora do limite: {campo}"
    return None


def _timestamp_valido(timestamp):
    try:
        instante = datetime.fromisoformat(timestamp.replace("Z", "+00:00"))
    except ValueError:
        return False
    return instante.tzinfo is not None


def _topico_valido(topico, mensagem):
    partes = topico.split("/")
    if len(partes) != 5:
        return False
    prefixo, ambiente, origem, categoria, identificador = partes
    return (
        prefixo == "dsm"
        and ambiente != ""
        and origem == mensagem["origin"]
        and categoria == mensagem["category"]
        and identificador != ""
    )


def _registrar_mensagem_invalida(motivo, logger_, erro=None):
    logger_.warning("Mensagem inválida descartada: %s", motivo)
    raise MensagemInvalida(motivo) from erro
