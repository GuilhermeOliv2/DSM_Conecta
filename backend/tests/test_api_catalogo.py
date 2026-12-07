from fastapi.testclient import TestClient

from ingestor.api import criar_app


class RepositorioFalso:
    async def listar_desde(self, instante):
        return []

    async def listar_conteudo(self):
        return [
            {
                "id": "11111111-1111-4111-8111-111111111111",
                "title": "Conheça o curso de DSM",
                "description": "Informações sobre o curso.",
                "category": "curso",
                "image_url": None,
            }
        ]


def test_matriz_curricular_retorna_as_40_disciplinas_agrupadas():
    cliente = TestClient(criar_app(RepositorioFalso()))

    resposta = cliente.get("/course/curriculum")

    assert resposta.status_code == 200
    semestres = resposta.json()
    assert [semestre["semester"] for semestre in semestres] == list(range(1, 7))
    assert [len(semestre["subjects"]) for semestre in semestres] == [
        6,
        6,
        7,
        7,
        7,
        7,
    ]
    assert semestres[0]["subjects"][0]["name"] == (
        "Algoritmos e Lógica de Programação"
    )


def test_eventos_retorna_agenda_vazia_ate_existirem_eventos_publicados():
    cliente = TestClient(criar_app(RepositorioFalso()))

    resposta = cliente.get("/events")

    assert resposta.status_code == 200
    assert resposta.json() == []


def test_eventos_aceita_filtro_de_categoria():
    cliente = TestClient(criar_app(RepositorioFalso()))

    resposta = cliente.get("/events?category=EVENTO")

    assert resposta.status_code == 200
    assert resposta.json() == []


def test_eventos_rejeita_categoria_desconhecida():
    cliente = TestClient(criar_app(RepositorioFalso()))

    resposta = cliente.get("/events?category=INVALIDA")

    assert resposta.status_code == 422


def test_conteudo_publico_retorna_destaques_do_repositorio():
    cliente = TestClient(criar_app(RepositorioFalso()))

    resposta = cliente.get("/api/v1/content")

    assert resposta.status_code == 200
    assert resposta.json() == [
        {
            "id": "11111111-1111-4111-8111-111111111111",
            "title": "Conheça o curso de DSM",
            "description": "Informações sobre o curso.",
            "category": "curso",
            "image_url": None,
        }
    ]


def test_cors_permite_porta_dinamica_do_servidor_flutter(monkeypatch):
    monkeypatch.delenv("CORS_ALLOWED_ORIGINS", raising=False)
    cliente = TestClient(criar_app(RepositorioFalso()))

    resposta = cliente.options(
        "/course/curriculum",
        headers={
            "Origin": "http://localhost:55281",
            "Access-Control-Request-Method": "GET",
        },
    )

    assert resposta.status_code == 200
    assert resposta.headers["access-control-allow-origin"] == (
        "http://localhost:55281"
    )
