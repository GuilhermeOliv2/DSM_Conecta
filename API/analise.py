import math
from collections import Counter
from datetime import datetime, timedelta, timezone


JANELA_PADRAO = timedelta(minutes=5)
LIMIAR_DESVIOS_PADRAO = 2.0
INTERVALOS_POR_JANELA = 5


def gerar_metricas(
    eventos,
    *,
    agora=None,
    janela=JANELA_PADRAO,
    limiar_desvios=LIMIAR_DESVIOS_PADRAO,
):
    agora = agora or datetime.now(timezone.utc)
    inicio = agora - janela
    eventos_recentes = [
        evento
        for evento in eventos
        if inicio <= _instante(evento["timestamp"]) <= agora
    ]

    acessos_por_conteudo = Counter(
        _tela(evento["payload"])
        for evento in eventos_recentes
        if evento["category"] == "interacao"
        and _tela(evento["payload"]) is not None
    )
    distribuicao_questionario = Counter(
        _perfil(evento["payload"])
        for evento in eventos_recentes
        if evento["category"] == "quiz"
        and _perfil(evento["payload"]) is not None
    )
    presencas_por_evento = Counter(
        _id_evento_presenca(evento["payload"])
        for evento in eventos_recentes
        if evento["category"] == "presenca"
    )

    contagens_intervalos = _contar_acessos_por_intervalo(
        eventos_recentes, inicio, janela
    )
    media_movel = sum(contagens_intervalos[:-1]) / (
        INTERVALOS_POR_JANELA - 1
    )
    desvio_padrao = _desvio_padrao(contagens_intervalos[:-1])
    acessos_intervalo_atual = contagens_intervalos[-1]
    limite = media_movel + limiar_desvios * desvio_padrao

    return {
        "window_seconds": int(janela.total_seconds()),
        "active_visitors": len(
            {
                evento["session_id"]
                for evento in eventos_recentes
                if evento.get("origin") == "app"
            }
        ),
        "presences": sum(presencas_por_evento.values()),
        "presences_by_event": [
            {"event_id": event_id, "count": count}
            for event_id, count in sorted(presencas_por_evento.items())
        ],
        "content_ranking": [
            {"content": conteudo, "accesses": total}
            for conteudo, total in acessos_por_conteudo.most_common()
        ],
        "quiz_distribution": dict(sorted(distribuicao_questionario.items())),
        "analysis": {
            "window_accesses": sum(contagens_intervalos),
            "moving_average": media_movel,
            "standard_deviation": desvio_padrao,
            "threshold": limite,
            "anomaly_detected": acessos_intervalo_atual > limite,
        },
    }


def _instante(valor):
    if isinstance(valor, datetime):
        instante = valor
    else:
        instante = datetime.fromisoformat(valor.replace("Z", "+00:00"))
    if instante.tzinfo is None:
        raise ValueError("O timestamp do evento precisa incluir fuso horário.")
    return instante.astimezone(timezone.utc)


def _tela(payload):
    tela = payload.get("tela") or payload.get("screen")
    return tela if isinstance(tela, str) and tela else None


def _perfil(payload):
    perfil = payload.get("profile") or payload.get("perfil")
    return perfil if isinstance(perfil, str) and perfil else None


def _id_evento_presenca(payload):
    event_id = payload.get("event_id", payload.get("evento_id"))
    return str(event_id) if event_id is not None else "unassigned"


def _contar_acessos_por_intervalo(eventos, inicio, janela):
    tamanho_intervalo = janela / INTERVALOS_POR_JANELA
    contagens = [0] * INTERVALOS_POR_JANELA
    for evento in eventos:
        if evento["category"] != "interacao":
            continue
        posicao = int(
            (_instante(evento["timestamp"]) - inicio) / tamanho_intervalo
        )
        contagens[min(posicao, INTERVALOS_POR_JANELA - 1)] += 1
    return contagens


def _desvio_padrao(valores):
    media = sum(valores) / len(valores)
    variancia = sum((valor - media) ** 2 for valor in valores) / len(valores)
    return math.sqrt(variancia)
