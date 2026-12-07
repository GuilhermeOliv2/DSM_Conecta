# Relatório de ensaios dos requisitos não funcionais

## Ambiente

- Docker Compose local com Mosquitto, PostgreSQL/TimescaleDB, API FastAPI e consumidor.
- API protegida por login (`API_ADMIN_USERNAME` e `API_ADMIN_PASSWORD`) e token JWT.
- Data dos ensaios: 28/11/2026.

## Resultados

| Requisito | Resultado | Evidência |
| --- | --- | --- |
| RNF04 | Pendente | Cinco execuções finais tiveram p95 de 1.934,18 ms, 472,85 ms, 94,50 ms, 74,88 ms e 87,81 ms. O caso final não foi estável; o limite é 500 ms. |
| RNF05 | Concluído | Evento visível no PostgreSQL e no ranking da API em 2,10 s nesta repetição. Limite: 3 s. |
| RNF06 | Concluído | 1000 clientes MQTT conectados; 600 mensagens a 59,995 msg/s, todas confirmadas via QoS 1 e persistidas. Drenagem da persistência: 19,81 s. |
| RNF08 | Concluído | Consulta e análise sobre tabela temporária com 1 milhão de linhas: 37,33 ms no total nesta repetição. Limite: 2 s. |

## Detalhes e ressalvas

### RNF04 — latência da API

Cinco medições finais usaram 100 requisições e concorrência 10. Quatro passaram, mas a primeira teve 10 timeouts e p95 de 1.934,18 ms. A medição anterior após aquecimento teve outros p95 entre 55,49 ms e 1.377,38 ms, confirmando que o resultado não é estável.

A investigação separou o banco da API: a consulta PostgreSQL direta teve p95 de 4,95 ms em 20 execuções, com índices existentes para `event_timestamp`; os containers não apresentaram pressão de memória ou CPU relevante. Uma alteração experimental da TTL do cache de 0,5 s para 2 s foi revertida, pois não produziu estabilidade comprovável. Nenhuma correção adicional foi aplicada sem evidência direta de uma causa no código.

O roteiro mede RNF04 antes dos ensaios E2E e MQTT, portanto a carga MQTT não pode explicar os valores isolados. Como não existe uma sequência consistente de cinco execuções abaixo de 500 ms, o requisito permanece pendente.

### RNF05 — visibilidade ponta a ponta

O ensaio publicou um evento MQTT com identificador único e verificou a persistência no PostgreSQL e a presença do conteúdo correspondente no ranking da API. Nesta repetição, o tempo ponta a ponta foi 2,10 s. Esta validação usa o cliente MQTT do roteiro, não uma interação iniciada pelo aplicativo Flutter real.

### RNF06 — clientes MQTT e persistência

O ensaio manteve 1000 conexões MQTT simultâneas durante a publicação de 600 mensagens em 10 s. Todas receberam confirmação QoS 1 e foram encontradas no PostgreSQL; a taxa medida foi 59,995 msg/s. A confirmação do broker e a persistência no banco foram verificadas separadamente. A drenagem até a persistência completa levou 19,81 s. O gerador foi corrigido para publicar exatamente a quantidade solicitada e comparar a taxa mínima de 50 msg/s.

### RNF08 — consulta com um milhão de registros

O ensaio criou uma tabela temporária com o esquema e índices usados pela telemetria, carregou um milhão de linhas e executou o filtro temporal e a agregação do motor de métricas. Nesta repetição, consulta e análise somaram 37,33 ms. A tabela temporária evitou deixar carga sintética permanente no banco.

## Comandos

Ensaio integrado de RNF04, RNF05, RNF06 e RNF08:

```powershell
python backend/ensaios_rnf.py --mqtt-clients 1000 --requests 100 --concurrency 10 --load-messages 50 --load-duration 10
```

Medição isolada de RNF04:

```powershell
python backend/ensaios_rnf.py --skip-e2e --skip-load --skip-million --requests 100 --concurrency 10
```

Os ensaios também podem ser separados com `--skip-api`, `--skip-e2e`, `--skip-load` e `--skip-million`.

## Validações complementares

- Backend: 86 testes aprovados na execução final; flake8 sem erros.
- Flutter: análise, testes e build Web passaram em execução anterior desta homologação.
- Aplicativo real: o `TelemetryService` do Flutter implementa publicação MQTT QoS 1, mas a homologação executada pelo roteiro não iniciou uma interação em uma sessão real do aplicativo. A validação ponta a ponta pelo app não foi concluída nesta rodada.
- Builds Android e Windows não foram concluídos por dependências locais ausentes (Android SDK e suporte a symlinks/Developer Mode no Windows).
- TLS de produção não foi validado neste ambiente local; deve ser terminado em proxy reverso na implantação.
