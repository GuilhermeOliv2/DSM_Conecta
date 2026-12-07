from ensaios_rnf import (
    ensaiar_consulta_milhao,
    obter_token,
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


def test_obter_token_faz_login_na_api(monkeypatch):
    chamadas = []

    class Resposta:
        def __enter__(self):
            return self

        def __exit__(self, *_):
            return False

        def read(self):
            return b'{"access_token": "jwt-de-teste"}'

    def urlopen(requisicao, timeout):
        chamadas.append(requisicao)
        return Resposta()

    monkeypatch.setattr("ensaios_rnf.urlopen", urlopen)

    token = obter_token("http://api.teste", "coordenacao", "senha")

    assert token == "jwt-de-teste"
    assert chamadas[0].full_url == "http://api.teste/api/v1/auth/token"
    assert chamadas[0].data == (
        b'{"username": "coordenacao", "password": "senha"}'
    )


def test_ensaio_do_milhao_usa_a_analise_da_api(monkeypatch):
    class Cursor:
        def __enter__(self):
            return self

        def __exit__(self, *_):
            return False

        def execute(self, *_):
            pass

        def fetchall(self):
            return []

    class Conexao(Cursor):
        def cursor(self):
            return Cursor()

    class Psycopg2:
        @staticmethod
        def connect(**_):
            return Conexao()

    monkeypatch.setattr(
        "ensaios_rnf.obter_configuracao_banco", lambda: (Psycopg2, {})
    )

    resultado = ensaiar_consulta_milhao()

    assert resultado["rows_in_window"] == 0
