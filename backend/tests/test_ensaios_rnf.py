from ensaios_rnf import (
    aguardar_confirmacoes,
    carga_mqtt_atendeu_requisito,
    evento_visivel_no_resumo,
    _mqtt_pacote_conectar,
    percentual,
)


def test_percentil_95_encontra_valor_adequado():
    valores = list(range(1, 101))

    assert percentual(valores, 95) == 95


def test_percentil_95_retorna_zero_sem_amostras():
    assert percentual([], 95) == 0


def test_carga_mqtt_valida_taxa_minima_independentemente_da_quantidade():
    assert carga_mqtt_atendeu_requisito(
        taxa=60,
        confirmadas=600,
        entregues=600,
        publicados=600,
    )
    assert not carga_mqtt_atendeu_requisito(
        taxa=49,
        confirmadas=600,
        entregues=600,
        publicados=600,
    )


def test_aguardar_confirmacoes_conta_somente_publicacoes_confirmadas():
    class PublicacaoFalsa:
        def __init__(self, confirmada):
            self.confirmada = confirmada
            self.esperou = False

        def wait_for_publish(self, timeout):
            self.esperou = timeout > 0

        def is_published(self):
            return self.confirmada

    publicacoes = [
        PublicacaoFalsa(True),
        PublicacaoFalsa(False),
        PublicacaoFalsa(True),
    ]

    assert aguardar_confirmacoes(publicacoes) == 2
    assert all(publicacao.esperou for publicacao in publicacoes)


def test_evento_so_e_considerado_visivel_quando_aparece_no_ranking():
    resposta = {
        "content_ranking": [
            {"content": "outra-tela", "accesses": 3},
            {"content": "tela-do-ensaio", "accesses": 1},
        ],
    }

    assert evento_visivel_no_resumo(resposta, "tela-do-ensaio")
    assert not evento_visivel_no_resumo(resposta, "nao-publicada")


def test_pacote_de_conexao_do_ensaio_usa_mqtt_311_com_credenciais():
    pacote = _mqtt_pacote_conectar("cliente", "usuario", "senha")

    assert pacote[0] == 0x10
    assert pacote[2:12] == b"\x00\x04MQTT\x04\xc2\x00\x78"
    assert b"\x00\x07cliente\x00\x07usuario\x00\x05senha" in pacote
