import asyncio
import argparse
import json
import os
import struct
import sys
import time
import uuid
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
from http.client import HTTPConnection, HTTPException, HTTPSConnection
from pathlib import Path
from threading import local
from urllib.parse import urlsplit, urlunsplit
from urllib.request import Request, urlopen


ROOT = Path(__file__).resolve().parents[1]
_http_local = local()


def carregar_env():
    valores = {}
    arquivo = ROOT / ".env"
    if arquivo.exists():
        for linha in arquivo.read_text(encoding="utf-8").splitlines():
            linha = linha.strip()
            if not linha or linha.startswith("#") or "=" not in linha:
                continue
            chave, valor = linha.split("=", 1)
            valores[chave.strip()] = valor.strip().strip("\"'")
    for chave, valor in valores.items():
        os.environ.setdefault(chave, valor)


def percentual(valores, percentil):
    if not valores:
        return 0.0
    ordenados = sorted(valores)
    indice = min(
        len(ordenados) - 1,
        max(0, int((len(ordenados) * percentil + 99) // 100) - 1),
    )
    return ordenados[indice]


def obter_configuracao_banco():
    carregar_env()
    import psycopg2

    ausentes = [
        chave
        for chave in ("POSTGRES_DB", "POSTGRES_USER", "POSTGRES_PASSWORD")
        if not os.getenv(chave)
    ]
    if ausentes:
        raise RuntimeError(
            "Configure POSTGRES_DB, POSTGRES_USER e POSTGRES_PASSWORD."
        )
    return psycopg2, {
        "dbname": os.environ["POSTGRES_DB"],
        "user": os.environ["POSTGRES_USER"],
        "password": os.environ["POSTGRES_PASSWORD"],
        "host": os.getenv("POSTGRES_HOST", "127.0.0.1"),
        "port": os.getenv("POSTGRES_PORT", "5432"),
    }


def obter_token(url, usuario, senha):
    requisicao = Request(
        f"{url}/api/v1/auth/token",
        data=json.dumps({"username": usuario, "password": senha}).encode(),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urlopen(requisicao, timeout=5) as resposta:
        return json.loads(resposta.read())["access_token"]


def chamada_api(url, token):
    inicio = time.perf_counter()
    partes = urlsplit(url)
    esquema = partes.scheme.lower()
    if esquema not in ("http", "https") or partes.hostname is None:
        raise ValueError("A URL da API deve usar HTTP ou HTTPS.")
    chave_conexao = (esquema, partes.hostname, partes.port)
    conexoes = getattr(_http_local, "conexoes", None)
    if conexoes is None:
        conexoes = {}
        _http_local.conexoes = conexoes
    conexao = conexoes.get(chave_conexao)
    if conexao is None:
        tipo_conexao = HTTPSConnection if esquema == "https" else HTTPConnection
        conexao = tipo_conexao(
            partes.hostname,
            partes.port,
            timeout=5,
        )
        conexoes[chave_conexao] = conexao

    caminho = urlunsplit(("", "", partes.path or "/", partes.query, ""))
    try:
        conexao.request(
            "GET",
            caminho,
            headers={
                "Authorization": f"Bearer {token}",
                "Accept": "application/json",
            },
        )
        resposta = conexao.getresponse()
        payload = json.loads(resposta.read())
        return (
            time.perf_counter() - inicio,
            payload,
            resposta.status,
        )
    except (HTTPException, OSError):
        conexao.close()
        conexoes.pop(chave_conexao, None)
        raise


def evento_visivel_no_resumo(resumo, tela):
    if not isinstance(resumo, dict):
        return False
    ranking = resumo.get("content_ranking")
    if not isinstance(ranking, list):
        return False
    return any(
        isinstance(item, dict)
        and item.get("content") == tela
        and isinstance(item.get("accesses"), int)
        and item["accesses"] > 0
        for item in ranking
    )


def ensaiar_api(url, token, requisicoes=100, concorrencia=10):
    endpoint = f"{url}/api/v1/metrics/analysis?window_minutes=5"
    erros = []

    try:
        chamada_api(endpoint, token)
    except (HTTPException, OSError, TimeoutError):
        pass

    def executar(_):
        try:
            latencia, _, status = chamada_api(endpoint, token)
            if status != 200:
                erros.append(status)
            return latencia
        except (HTTPException, OSError, TimeoutError) as erro:
            erros.append(type(erro).__name__)
            return None

    with ThreadPoolExecutor(max_workers=concorrencia) as executor:
        latencias = [
            valor
            for valor in executor.map(executar, range(requisicoes))
            if valor is not None
        ]

    p95 = percentual(latencias, 95)
    return {
        "requests": requisicoes,
        "successful": len(latencias),
        "errors": erros,
        "p95_seconds": p95,
        "p95_ms": p95 * 1000,
        "rnf04_pass": bool(latencias)
        and len(erros) == 0
        and p95 * 1000 <= 500,
    }


def ensaiar_e2e(url, token, timeout=3):
    carregar_env()
    psycopg2, config = obter_configuracao_banco()
    import paho.mqtt.client as mqtt

    event_id = f"rnf-e2e-{uuid.uuid4()}"
    tela = f"rnf-e2e-{uuid.uuid4().hex}"
    publicado = datetime.now(timezone.utc)
    payload = {
        "event_id": event_id,
        "session_id": "ensaio-rnf",
        "category": "interacao",
        "origin": "app",
        "timestamp": publicado.isoformat(),
        "schema_version": "1.0",
        "payload": {"tela": tela},
    }

    cliente = mqtt.Client(
        callback_api_version=mqtt.CallbackAPIVersion.VERSION2,
        client_id=f"ensaio-rnf-{uuid.uuid4().hex}",
    )
    cliente.username_pw_set(
        os.environ["MQTT_USER"],
        os.environ["MQTT_PASSWORD"],
    )
    cliente.connect(
        os.getenv("MQTT_HOST", "127.0.0.1"),
        int(os.getenv("MQTT_PORT", "1883")),
        30,
    )
    cliente.loop_start()
    inicio = time.perf_counter()
    resultado = cliente.publish(
        f"dsm/prod/app/interacao/{tela}",
        json.dumps(payload),
        qos=1,
    )
    resultado.wait_for_publish()

    observou_banco = False
    observou_api = False
    ultima_api = None
    while time.perf_counter() - inicio <= timeout:
        if not observou_banco:
            with psycopg2.connect(**config) as conexao:
                with conexao.cursor() as cursor:
                    cursor.execute(
                        "SELECT 1 FROM telemetry_event "
                        "WHERE event_id = %s",
                        (event_id,),
                    )
                    observou_banco = cursor.fetchone() is not None
        if observou_banco and not observou_api:
            try:
                _, ultima_api, status = chamada_api(
                    f"{url}/api/v1/metrics/analysis?window_minutes=5",
                    token,
                )
                observou_api = (
                    status == 200
                    and evento_visivel_no_resumo(ultima_api, tela)
                )
            except (HTTPException, OSError, TimeoutError):
                pass
        if observou_banco and observou_api:
            break
        time.sleep(0.05)

    cliente.loop_stop()
    cliente.disconnect()
    elapsed = time.perf_counter() - inicio
    return {
        "event_id": event_id,
        "publication_to_persistence_seconds": elapsed,
        "observed_in_database": observou_banco,
        "observed_in_api": observou_api,
        "api_response": ultima_api,
        "rnf05_pass": observou_banco
        and observou_api
        and elapsed <= timeout,
    }


def aguardar_confirmacoes(publicacoes, timeout=30):
    limite = time.perf_counter() + timeout
    confirmadas = 0
    for publicacao in publicacoes:
        restante = limite - time.perf_counter()
        if restante <= 0:
            break
        try:
            publicacao.wait_for_publish(timeout=restante)
        except (RuntimeError, ValueError):
            continue
        if publicacao.is_published():
            confirmadas += 1
    return confirmadas


def carga_mqtt_atendeu_requisito(
    taxa,
    confirmadas,
    entregues,
    publicados,
    taxa_minima=50,
):
    return (
        taxa >= taxa_minima
        and confirmadas >= publicados
        and entregues >= publicados
    )


def _mqtt_codificar_tamanho(tamanho):
    resultado = bytearray()
    while True:
        digito = tamanho % 128
        tamanho //= 128
        if tamanho:
            digito |= 0x80
        resultado.append(digito)
        if not tamanho:
            return bytes(resultado)


def _mqtt_codificar_texto(valor):
    texto = valor.encode("utf-8")
    return struct.pack("!H", len(texto)) + texto


def _mqtt_pacote_conectar(client_id, usuario, senha):
    corpo = (
        b"\x00\x04MQTT\x04\xc2\x00\x78"
        + _mqtt_codificar_texto(client_id)
        + _mqtt_codificar_texto(usuario)
        + _mqtt_codificar_texto(senha)
    )
    return b"\x10" + _mqtt_codificar_tamanho(len(corpo)) + corpo


async def _conectar_cliente_mqtt(indice, semaforo, conexoes):
    async with semaforo:
        leitor, escritor = await asyncio.wait_for(
            asyncio.open_connection(
                os.getenv("MQTT_HOST", "127.0.0.1"),
                int(os.getenv("MQTT_PORT", "1883")),
            ),
            timeout=10,
        )
        conexoes.append(escritor)
        escritor.write(
            _mqtt_pacote_conectar(
                f"homolog-rnf06-{indice}-{uuid.uuid4().hex[:8]}",
                os.environ["MQTT_USER"],
                os.environ["MQTT_PASSWORD"],
            )
        )
        await escritor.drain()

        primeiro_byte = await asyncio.wait_for(leitor.readexactly(1), timeout=10)
        tamanho_restante = 0
        multiplicador = 1
        while True:
            byte = await asyncio.wait_for(leitor.readexactly(1), timeout=10)
            tamanho_restante += (byte[0] & 0x7F) * multiplicador
            if not byte[0] & 0x80:
                break
            multiplicador *= 128
        resposta = await asyncio.wait_for(
            leitor.readexactly(tamanho_restante),
            timeout=10,
        )
        if (
            primeiro_byte != b"\x20"
            or tamanho_restante != 2
            or resposta[1] != 0
        ):
            raise RuntimeError(
                f"Broker recusou cliente de ensaio {indice}."
            )


async def ensaiar_carga_mqtt_com_clientes(
    clientes=1000,
    mensagens=50,
    duracao=10,
):
    if clientes < 1:
        raise ValueError("A quantidade de clientes deve ser positiva.")

    carregar_env()
    conexoes = []
    tarefas = []
    semaforo = asyncio.Semaphore(100)
    try:
        tarefas = [
            asyncio.create_task(
                _conectar_cliente_mqtt(indice, semaforo, conexoes)
            )
            for indice in range(clientes)
        ]
        await asyncio.gather(*tarefas)
        carga = await asyncio.to_thread(
            ensaiar_carga_mqtt,
            mensagens,
            duracao,
        )
        return {
            "simultaneous_clients": len(conexoes),
            **carga,
            "rnf06_full_pass": len(conexoes) == clientes
            and carga["rnf06_target_rate_pass"],
        }
    finally:
        for tarefa in tarefas:
            if not tarefa.done():
                tarefa.cancel()
        if tarefas:
            await asyncio.gather(*tarefas, return_exceptions=True)
        for conexao in conexoes:
            conexao.close()
        if conexoes:
            await asyncio.gather(
                *(conexao.wait_closed() for conexao in conexoes),
                return_exceptions=True,
            )


def ensaiar_carga_mqtt(mensagens=50, duracao=10):
    carregar_env()
    import paho.mqtt.client as mqtt
    psycopg2, config = obter_configuracao_banco()

    cliente = mqtt.Client(
        callback_api_version=mqtt.CallbackAPIVersion.VERSION2,
        client_id=f"ensaio-carga-{uuid.uuid4().hex}",
    )
    cliente.username_pw_set(
        os.environ["MQTT_USER"],
        os.environ["MQTT_PASSWORD"],
    )
    cliente.connect(
        os.getenv("MQTT_HOST", "127.0.0.1"),
        int(os.getenv("MQTT_PORT", "1883")),
        30,
    )
    cliente.loop_start()

    inicio = time.perf_counter()
    intervalo = duracao / mensagens if mensagens > 0 else duracao
    lote_id = f"rnf-load-{uuid.uuid4()}"
    fim = inicio + duracao
    proximo_envio = inicio
    publicados = 0
    publicacoes = []
    while time.perf_counter() < fim:
        payload = {
            "event_id": f"{lote_id}-{publicados}",
            "session_id": "ensaio-carga",
            "category": "interacao",
            "origin": "app",
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "schema_version": "1.0",
            "payload": {"tela": "ensaio-carga"},
        }
        publicacoes.append(
            cliente.publish(
                "dsm/prod/app/interacao/ensaio_carga",
                json.dumps(payload),
                qos=1,
            )
        )
        publicados += 1
        proximo_envio += intervalo
        espera = proximo_envio - time.perf_counter()
        if espera > 0:
            time.sleep(espera)

    elapsed = time.perf_counter() - inicio
    confirmadas = aguardar_confirmacoes(publicacoes)
    cliente.loop_stop()
    cliente.disconnect()
    entregues = 0
    inicio_persistencia = time.perf_counter()
    limite_persistencia = inicio_persistencia + 120
    with psycopg2.connect(**config) as conexao:
        with conexao.cursor() as cursor:
            while time.perf_counter() < limite_persistencia:
                cursor.execute(
                    "SELECT count(*) FROM telemetry_event "
                    "WHERE event_id LIKE %s",
                    (f"{lote_id}-%",),
                )
                entregues = cursor.fetchone()[0]
                if entregues >= publicados:
                    break
                time.sleep(0.25)
    persistencia_segundos = time.perf_counter() - inicio_persistencia
    taxa = publicados / elapsed
    return {
        "batch_id": lote_id,
        "messages": publicados,
        "messages_acknowledged": confirmadas,
        "messages_persisted": entregues,
        "duration_seconds": elapsed,
        "rate_messages_per_second": taxa,
        "persistence_drain_seconds": persistencia_segundos,
        "rnf06_target_rate_pass": carga_mqtt_atendeu_requisito(
            taxa,
            confirmadas,
            entregues,
            publicados,
        ),
    }


def ensaiar_consulta_milhao():
    if str(ROOT) not in sys.path:
        sys.path.insert(0, str(ROOT))
    from API.analise import gerar_metricas

    psycopg2, config = obter_configuracao_banco()
    janela = timedelta(minutes=5)
    with psycopg2.connect(**config) as conexao:
        with conexao.cursor() as cursor:
            cursor.execute(
                """
                CREATE TEMP TABLE rnf_milhao (
                    event_id TEXT PRIMARY KEY,
                    session_id TEXT NOT NULL,
                    category TEXT NOT NULL,
                    origin TEXT NOT NULL,
                    event_timestamp TIMESTAMPTZ NOT NULL,
                    schema_version TEXT NOT NULL,
                    payload JSONB NOT NULL
                ) ON COMMIT DROP
                """
            )
            cursor.execute(
                """
                INSERT INTO rnf_milhao (
                    event_id, session_id, category, origin,
                    event_timestamp, schema_version, payload
                )
                SELECT
                    'rnf-' || numero::text,
                    'session-' || numero::text,
                    'interacao',
                    'app',
                    CURRENT_TIMESTAMP - (numero * INTERVAL '1 second'),
                    '1.0',
                    '{"tela":"matriz_curricular"}'::jsonb
                FROM generate_series(1, 1000000) AS numero
                """
            )
            cursor.execute(
                """
                CREATE INDEX idx_rnf_milhao_timestamp
                    ON rnf_milhao (event_timestamp)
                """
            )
            cursor.execute(
                """
                CREATE INDEX idx_rnf_milhao_category_timestamp
                    ON rnf_milhao (category, event_timestamp)
                """
            )
            cursor.execute("ANALYZE rnf_milhao")
            agora = datetime.now(timezone.utc)
            inicio = time.perf_counter()
            cursor.execute(
                """
                SELECT event_id, session_id, category, origin,
                       event_timestamp, payload
                FROM rnf_milhao
                WHERE event_timestamp >= %s
                ORDER BY event_timestamp
                """,
                (agora - janela,),
            )
            linhas = cursor.fetchall()
            consulta = time.perf_counter() - inicio
            eventos = [
                {
                    "event_id": linha[0],
                    "session_id": linha[1],
                    "category": linha[2],
                    "origin": linha[3],
                    "timestamp": linha[4],
                    "payload": linha[5],
                }
                for linha in linhas
            ]
            inicio = time.perf_counter()
            gerar_metricas(eventos, agora=agora, janela=janela)
            analise = time.perf_counter() - inicio
    elapsed = consulta + analise
    return {
        "rows": 1_000_000,
        "rows_in_window": len(eventos),
        "query_seconds": consulta,
        "query_ms": consulta * 1000,
        "analysis_seconds": analise,
        "analysis_ms": analise * 1000,
        "total_seconds": elapsed,
        "total_ms": elapsed * 1000,
        "rnf08_pass": elapsed < 2,
    }


def main():
    parser = argparse.ArgumentParser(
        description="Executa ensaios dos requisitos não funcionais."
    )
    parser.add_argument(
        "--url",
        default=os.getenv("API_BASE_URL", "http://127.0.0.1:8000"),
    )
    parser.add_argument(
        "--requests",
        type=int,
        default=100,
    )
    parser.add_argument(
        "--concurrency",
        type=int,
        default=10,
    )
    parser.add_argument(
        "--load-messages",
        type=int,
        default=50,
    )
    parser.add_argument(
        "--load-duration",
        type=int,
        default=10,
    )
    parser.add_argument(
        "--mqtt-clients",
        type=int,
        default=0,
        help="Mantém esta quantidade de clientes MQTT conectados durante a carga.",
    )
    parser.add_argument(
        "--skip-api",
        action="store_true",
    )
    parser.add_argument(
        "--skip-e2e",
        action="store_true",
    )
    parser.add_argument(
        "--skip-load",
        action="store_true",
    )
    parser.add_argument(
        "--skip-million",
        action="store_true",
    )
    argumentos = parser.parse_args()
    carregar_env()
    usuario = os.getenv("API_ADMIN_USERNAME")
    senha = os.getenv("API_ADMIN_PASSWORD")
    if not usuario or not senha:
        raise RuntimeError(
            "Configure API_ADMIN_USERNAME e API_ADMIN_PASSWORD no arquivo .env."
        )
    token = obter_token(argumentos.url, usuario, senha)

    relatorio = {}
    if not argumentos.skip_api:
        relatorio["rnf04_api"] = ensaiar_api(
            argumentos.url,
            token,
            argumentos.requests,
            argumentos.concurrency,
        )
    if not argumentos.skip_e2e:
        relatorio["rnf05_e2e"] = ensaiar_e2e(argumentos.url, token)
    if not argumentos.skip_load:
        if argumentos.mqtt_clients:
            relatorio["rnf06_mqtt"] = asyncio.run(
                ensaiar_carga_mqtt_com_clientes(
                    argumentos.mqtt_clients,
                    argumentos.load_messages,
                    argumentos.load_duration,
                )
            )
        else:
            relatorio["rnf06_mqtt"] = ensaiar_carga_mqtt(
                argumentos.load_messages,
                argumentos.load_duration,
            )
    if not argumentos.skip_million:
        relatorio["rnf08_database"] = ensaiar_consulta_milhao()
    print(json.dumps(relatorio, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
