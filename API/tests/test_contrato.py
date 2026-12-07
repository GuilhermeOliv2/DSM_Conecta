import json
from pathlib import Path

from API.main import app

CONTRATO = Path(__file__).resolve().parents[2] / "docs" / "openapi.json"


def test_contrato_publicado_corresponde_a_api():
    publicado = json.loads(CONTRATO.read_text(encoding="utf-8"))

    assert publicado == json.loads(json.dumps(app.openapi()))
