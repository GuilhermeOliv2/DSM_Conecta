from datetime import datetime, timedelta, timezone

from ingestor.analise import gerar_metricas


AGORA = datetime(2026, 1, 1, 12, 0, tzinfo=timezone.utc)


def evento(minutos_antes, category="interacao", **payload):
    return {
        "event_id": f"evt-{minutos_antes}-{category}-{len(payload)}",
        "session_id": f"sess-{minutos_antes}",
        "category": category,
        "origin": "app",
        "timestamp": AGORA - timedelta(minutes=minutos_antes),
        "payload": payload,
    }


def test_metricas_agregam_sessoes_presencas_ranking_e_questionario():
    eventos = [
        evento(1, "interacao", tela="matriz"),
        evento(2, "interacao", tela="matriz"),
        evento(3, "interacao", tela="projetos"),
        evento(1, "presenca", event_id="open-day"),
        evento(2, "quiz", profile="BACKEND_ENG"),
        evento(3, "quiz", profile="FRONTEND_UX"),
    ]

    metricas = gerar_metricas(eventos, agora=AGORA)

    assert metricas["active_visitors"] == 3
    assert metricas["presences"] == 1
    assert metricas["presences_by_event"] == [
        {"event_id": "open-day", "count": 1}
    ]
    assert metricas["content_ranking"] == [
        {"content": "matriz", "accesses": 2},
        {"content": "projetos", "accesses": 1},
    ]
    assert metricas["quiz_distribution"] == {
        "BACKEND_ENG": 1,
        "FRONTEND_UX": 1,
    }


def test_evento_fora_da_janela_nao_entra_nas_metricas():
    metricas = gerar_metricas(
        [evento(6, "interacao", tela="antiga")],
        agora=AGORA,
    )

    assert metricas["active_visitors"] == 0
    assert metricas["content_ranking"] == []


def test_payload_sem_conteudo_textual_nao_quebra_agregacao():
    metricas = gerar_metricas(
        [
            evento(1, "interacao", tela=["valor-invalido"]),
            evento(1, "quiz", profile={"valor-invalido": True}),
        ],
        agora=AGORA,
    )

    assert metricas["content_ranking"] == []
    assert metricas["quiz_distribution"] == {}


def test_desvio_de_acessos_ultrapassa_dois_desvios_padrao():
    eventos = [
        evento(4.5, "interacao", tela="curso"),
        evento(3.5, "interacao", tela="curso"),
        evento(2.5, "interacao", tela="curso"),
        evento(1.5, "interacao", tela="curso"),
        evento(0.5, "interacao", tela="curso"),
        evento(0.5, "interacao", tela="curso"),
        evento(0.5, "interacao", tela="curso"),
    ]

    metricas = gerar_metricas(eventos, agora=AGORA)

    assert metricas["analysis"]["moving_average"] == 1
    assert metricas["analysis"]["standard_deviation"] == 0
    assert metricas["analysis"]["anomaly_detected"] is True
    assert metricas["analysis"]["window_accesses"] == 7
