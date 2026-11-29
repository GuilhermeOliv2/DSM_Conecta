import pytest
from medicao_latencia import (
    LIMITE_SEGUNDOS,
    criar_mensagem,
    dentro_do_limite,
    latencia_da_mensagem,
    resumir,
)


def test_limite_e_de_tres_segundos_conforme_rnf05():
    assert LIMITE_SEGUNDOS == 3.0


def test_resumo_traz_quantidade_media_p95_e_maximo():
    latencias = [0.010, 0.020, 0.030, 0.040, 0.100]

    resumo = resumir(latencias)

    assert resumo["quantidade"] == 5
    assert resumo["media"] == pytest.approx(0.04)
    assert resumo["maximo"] == 0.100
    assert resumo["p95"] == 0.100


def test_p95_ignora_apenas_os_cinco_por_cento_mais_lentos():
    latencias = [0.01] * 99 + [5.0]

    resumo = resumir(latencias)

    assert resumo["p95"] == 0.01
    assert resumo["maximo"] == 5.0


def test_resumir_sem_medidas_e_erro():
    with pytest.raises(ValueError):
        resumir([])


def test_dentro_do_limite_usa_o_maximo():
    assert dentro_do_limite({"maximo": 2.9}) is True
    assert dentro_do_limite({"maximo": 3.0}) is True
    assert dentro_do_limite({"maximo": 3.1}) is False


def test_mensagem_de_teste_segue_o_contrato_e_leva_o_instante_de_envio():
    texto = criar_mensagem(7, enviado_em=1000.5)

    assert '"event_id": "latencia-7"' in texto
    assert '"origin": "totem"' in texto
    assert '"enviado_em": 1000.5' in texto


def test_latencia_e_a_diferenca_entre_recebimento_e_envio():
    texto = criar_mensagem(1, enviado_em=1000.0)

    assert latencia_da_mensagem(texto, recebido_em=1000.25) == pytest.approx(0.25)
