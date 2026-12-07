"""Mede a latencia entre publicar um evento no broker e recebe-lo por WebSocket.

O requisito RNF05 pede que um evento publicado fique visivel em ate 3 segundos.
A mensagem e publicada por MQTT comum (porta 1883) e lida por um assinante que
usa o WebSocket do Mosquitto (porta 9001), o mesmo caminho que o app Flutter web
e o painel usam.

Uso, na pasta backend, com MQTT_USER e MQTT_PASSWORD no ambiente:
    python medicao_latencia.py 200
"""
import json
import math
import os
import sys
import threading
import time

LIMITE_SEGUNDOS = 3.0
TOPICO = "dsm/teste/totem/sensor/latencia"


def criar_mensagem(numero, enviado_em):
    return json.dumps({
        "event_id": f"latencia-{numero}",
        "session_id": "medicao",
        "category": "sensor",
        "origin": "totem",
        "timestamp": "2026-11-28T12:00:00Z",
        "schema_version": "1.0",
        "payload": {"enviado_em": enviado_em},
    })


def latencia_da_mensagem(texto, recebido_em):
    return recebido_em - json.loads(texto)["payload"]["enviado_em"]


def resumir(latencias):
    if not latencias:
        raise ValueError("Nenhuma latencia medida")
    ordenadas = sorted(latencias)
    posicao_p95 = math.ceil(0.95 * len(ordenadas)) - 1
    return {
        "quantidade": len(ordenadas),
        "media": sum(ordenadas) / len(ordenadas),
        "p95": ordenadas[posicao_p95],
        "maximo": ordenadas[-1],
    }


def dentro_do_limite(resumo, limite=LIMITE_SEGUNDOS):
    return resumo["maximo"] <= limite


def medir(quantidade, host, porta_tcp, porta_ws, usuario, senha, espera=10.0):
    import paho.mqtt.client as mqtt

    latencias = []
    recebeu_todas = threading.Event()

    def ao_receber(client, userdata, message):
        latencias.append(
            latencia_da_mensagem(message.payload.decode("utf-8"), time.time())
        )
        if len(latencias) >= quantidade:
            recebeu_todas.set()

    assinante = mqtt.Client(
        callback_api_version=mqtt.CallbackAPIVersion.VERSION2,
        client_id="medicao-latencia-ws",
        transport="websockets",
    )
    assinante.username_pw_set(usuario, senha)
    assinante.on_message = ao_receber
    assinante.connect(host, porta_ws, keepalive=30)
    assinante.subscribe(TOPICO, qos=1)
    assinante.loop_start()
    time.sleep(1.0)

    publicador = mqtt.Client(
        callback_api_version=mqtt.CallbackAPIVersion.VERSION2,
        client_id="medicao-latencia-pub",
    )
    publicador.username_pw_set(usuario, senha)
    publicador.connect(host, porta_tcp, keepalive=30)
    publicador.loop_start()
    for numero in range(quantidade):
        publicador.publish(TOPICO, criar_mensagem(numero, time.time()), qos=1)
        time.sleep(0.02)

    recebeu_todas.wait(timeout=espera)
    publicador.loop_stop()
    publicador.disconnect()
    assinante.loop_stop()
    assinante.disconnect()
    return latencias


def main():
    quantidade = int(sys.argv[1]) if len(sys.argv) > 1 else 200
    latencias = medir(
        quantidade,
        host=os.getenv("MQTT_HOST", "127.0.0.1"),
        porta_tcp=int(os.getenv("MQTT_PORT", "1883")),
        porta_ws=int(os.getenv("MQTT_WS_PORT", "9001")),
        usuario=os.environ["MQTT_USER"],
        senha=os.environ["MQTT_PASSWORD"],
    )
    perdidas = quantidade - len(latencias)
    print(f"Publicadas: {quantidade} | recebidas por WebSocket: {len(latencias)}"
          f" | perdidas: {perdidas}")
    if not latencias:
        sys.exit(1)
    resumo = resumir(latencias)
    print(f"Media: {resumo['media'] * 1000:.1f} ms | p95: {resumo['p95'] * 1000:.1f} ms"
          f" | maximo: {resumo['maximo'] * 1000:.1f} ms")
    ok = dentro_do_limite(resumo) and perdidas == 0
    print(f"Limite de {LIMITE_SEGUNDOS:.0f} s (RNF05): {'ATENDIDO' if ok else 'NAO ATENDIDO'}")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
