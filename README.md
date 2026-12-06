# DSM Conecta

Aplicativo multiplataforma de divulgação do curso de **Desenvolvimento de Software Multiplataforma (DSM)**.

Além de divulgar o curso, o sistema coleta dados anônimos de navegação (telemetria) para medir o interesse nas ações de divulgação.

## Tecnologias

- **Flutter** — aplicativo (Android, Web e Desktop)
- **Python + FastAPI** — API e serviço de ingestão de dados
- **Eclipse Mosquitto** — broker MQTT que transporta as telemetrias
- **PostgreSQL + TimescaleDB** — banco de dados
- **Docker Compose** — sobe o Mosquitto e o banco de dados no ambiente local

## Pré-requisitos

- [Docker Desktop](https://www.docker.com/products/docker-desktop/)
- [Git](https://git-scm.com/)

## Ambiente local com Docker

O arquivo `docker-compose.yml` sobe dois serviços:

| Serviço | Container | Portas |
| :--- | :--- | :--- |
| Mosquitto (MQTT) | `mosquitto` | `1883` (MQTT), `9001` (WebSocket) |
| PostgreSQL/TimescaleDB | `dsm_conecta_db` | `5432` |

### 1. Criar o arquivo `.env`

Na raiz do projeto, crie um arquivo `.env` com as credenciais do banco e do broker MQTT. Ele não é versionado (está no `.gitignore`). Use o `.env.example` como modelo.

```
POSTGRES_USER=seu_usuario
POSTGRES_PASSWORD=sua_senha
POSTGRES_DB=nome_do_banco
MQTT_USER=seu_usuario_mqtt
MQTT_PASSWORD=sua_senha_mqtt
```

O broker exige autenticação: ao subir, o container cria o arquivo de senhas a partir de `MQTT_USER` e `MQTT_PASSWORD`. Clientes sem usuário e senha são recusados.

### 2. Subir os containers

```bash
docker compose up -d
```

Na primeira vez o Docker baixa as imagens; depois é só iniciar. O `-d` deixa rodando em segundo plano.

### 3. Conferir se subiu

```bash
docker compose ps
```

Os dois containers devem aparecer com status `Up`.

### 4. Testar

**Mosquitto** — entre no container e publique/assine uma mensagem. O broker exige o usuário e a senha do `.env`, que já estão disponíveis como variáveis dentro do container:

```bash
docker exec -it mosquitto sh
```

Dentro do container:

```sh
mosquitto_sub -t teste -v -u "$MQTT_USER" -P "$MQTT_PASSWORD" &
mosquitto_pub -t teste -m "funcionou" -u "$MQTT_USER" -P "$MQTT_PASSWORD"
```

Se aparecer `teste funcionou`, o broker está OK. Digite `exit` para sair.

Para confirmar que a autenticação está ativa, publique sem usuário. Deve responder `Connection Refused: not authorised`:

```sh
mosquitto_pub -t teste -m "sem login"
```

A porta `9001` aceita MQTT sobre WebSocket (usada pelo app Flutter na versão web), com as mesmas credenciais.

**PostgreSQL** — entre no container e rode uma query:

```bash
docker exec -it dsm_conecta_db psql -U seu_usuario -d nome_do_banco
```

Dentro do `psql`:

```sql
SELECT version();
```

Deve mostrar a versão do PostgreSQL com TimescaleDB. Digite `\q` para sair.

### 5. Executar a estrutura da série temporal

O arquivo [`postgres/init/query_serieTemporal.sql`](postgres/init/query_serieTemporal.sql)
contém as tabelas, o particionamento, as políticas de retenção e as
agregações da Iteração 3.

Em uma instalação nova, o Docker executa automaticamente os arquivos SQL da
pasta `postgres/init` durante a criação do banco. Para executar manualmente
com o container já iniciado:

```bash
docker exec -i dsm_conecta_db psql -U seu_usuario -d nome_do_banco < postgres/init/query_serieTemporal.sql
```

Se o banco já tiver sido criado, os scripts de inicialização não são
executados novamente automaticamente. Nesse caso, use o comando manual acima.
O SQL utiliza `IF NOT EXISTS` em suas estruturas principais, permitindo
reexecutá-lo sem recriar as tabelas existentes.

Para conferir as tabelas criadas:

```bash
docker exec -it dsm_conecta_db psql -U seu_usuario -d nome_do_banco -c "\dt"
```

As principais estruturas são `telemetry_event`, `telemetry_event_dedup`,
`telemetry_hourly`, `telemetry_daily` e `public_telemetry_daily`.

### Comandos úteis

| Ação | Comando |
| :--- | :--- |
| Ver logs | `docker compose logs -f` |
| Parar (mantém os dados) | `docker compose stop` |
| Iniciar de novo | `docker compose start` |
| Remover os containers | `docker compose down` |
| Remover containers e apagar os dados | `docker compose down -v` |

> Os dados do banco e do Mosquitto ficam nas pastas `postgres/data/` e `infra/mosquitto/`, então continuam existindo mesmo depois de `docker compose down`. Só `down -v` apaga tudo.

## Testes do backend

Os testes do módulo de validação de mensagens ficam em `backend/tests/` e usam o [pytest](https://docs.pytest.org/). É necessário ter o Python 3 instalado.

### 1. Instalar as dependências

```bash
cd backend
pip install -r requirements.txt
```

### 2. Rodar os testes

Dentro de `backend/`:

```bash
python -m pytest
```

Para ver também a cobertura de testes (a meta do projeto é no mínimo 70%):

```bash
python -m pytest --cov=ingestor
```

Também funciona rodando da raiz do repositório com `python -m pytest backend/tests`, que é como o CI executa.

### 3. Análise estática

Da raiz do repositório:

```bash
python -m flake8 backend
```

O CI roda esse comando e também reprova o pull request se a cobertura ficar abaixo de 70%.

> O desenvolvimento segue TDD: o teste é commitado antes do código que o faz passar, e o CI (GitHub Actions) roda a suíte a cada push e pull request.

## Receber leituras do sensor simulado via MQTT

O nó sensor publica eventos diretamente no broker MQTT, no tópico
`dsm/prod/totem/sensor/contagem`. O consumidor Python valida o JSON, o tópico
e os campos obrigatórios, exibindo `ACEITO` ou `RECUSADO` no terminal. Ele
serve só para conferir as mensagens e **não grava no banco**; para gravar, use
o serviço de ingestão descrito na próxima seção.

Com o broker iniciado e as credenciais do `.env` disponíveis, abra um terminal
para o consumidor:

```bash
cd backend
$env:MQTT_USER="seu_usuario_mqtt"
$env:MQTT_PASSWORD="sua_senha_mqtt"
python -m ingestor.mqtt_consumer
```

Em outro terminal, execute o nó sensor:

```bash
cd sensor_simulado
dart run -DMQTT_USER=seu_usuario_mqtt -DMQTT_PASSWORD=sua_senha_mqtt sensor_simulado.dart
```

Por padrão, o simulador conecta em `127.0.0.1:1883`. O endereço e a porta
podem ser alterados sem editar o código:

```bash
dart run -DMQTT_HOST=127.0.0.1 -DMQTT_PORT=1883 \
  -DMQTT_USER=seu_usuario_mqtt -DMQTT_PASSWORD=sua_senha_mqtt \
  sensor_simulado.dart
```

Cada publicação usa QoS 1 e retenção. O cliente também configura uma mensagem
de última vontade no tópico `dsm/prod/totem/sensor/status`. A API FastAPI
continua disponível para consultas e integrações HTTP, mas não substitui o
transporte MQTT exigido pela arquitetura.

## Serviço de ingestão (grava no PostgreSQL)

O serviço assina `dsm/prod/#` no broker, valida cada mensagem e grava as
válidas na tabela `telemetry_event` do PostgreSQL/TimescaleDB.

- **Repetidas:** o próprio banco descarta (`ON CONFLICT (event_id, occurred_at) DO NOTHING`) e o serviço registra no log.
- **Inválidas** (JSON quebrado, campo ausente, categoria ou origem fora da lista, tópico que não bate com a mensagem): vão para o log e não chegam ao banco.
- **Status** (tópicos terminados em `/status`): apenas registrados no log, pois não são eventos.
- **Falha do banco:** o serviço registra o erro e continua rodando.

Antes de rodar, é preciso:

1. Subir o broker e o banco: `docker compose up -d`.
2. Ter a tabela `telemetry_event` criada no banco. O esquema da série temporal está em definição e ainda não está versionado neste repositório.
3. Instalar as dependências: `python -m pip install -r backend/requirements.txt`.

> Se outro container PostgreSQL (de outro projeto) estiver usando a porta
> `5432` da máquina, o serviço conecta nele e falha com
> `password authentication failed`. Pare o outro container ou confira com
> `docker ps` qual deles publica a porta.

Na raiz do projeto, no PowerShell, carregue o `.env` e inicie o serviço:

```powershell
Get-Content .env | ForEach-Object { if ($_ -match '^([A-Z_]+)=(.*)$') { Set-Item "env:$($Matches[1])" $Matches[2] } }
cd backend
python -m ingestor.servico_ingestao
```

Variáveis usadas (todas já existem no `.env`): `MQTT_USER`, `MQTT_PASSWORD`,
`POSTGRES_USER`, `POSTGRES_PASSWORD` e `POSTGRES_DB` são obrigatórias;
`MQTT_HOST`, `MQTT_PORT`, `POSTGRES_HOST` e `POSTGRES_PORT` são opcionais
(padrão `127.0.0.1`, `1883` e `5432`).

Para encerrar, use `Ctrl+C`. Com o sensor publicando, confira o que foi gravado:

```powershell
docker compose exec postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT origin, category, count(*) FROM telemetry_event GROUP BY 1, 2;"'
```

Como funciona por dentro:

- Os eventos entram numa fila de 1000 posições e 4 trabalhadores assíncronos os gravam.
- Se a fila enche, o callback do MQTT fica esperando uma vaga e o cliente para de ler o broker. É a contrapressão (RNF09).
- A confirmação (QoS 1) ao broker é dada quando a mensagem entra na fila, e não quando é gravada. Se o serviço for derrubado, as mensagens que estavam na fila se perdem.

## Painel em tempo real

A pasta `painel_tempo_real/` tem uma página que assina o WebSocket do
Mosquitto (porta `9001`) e mostra, enquanto os eventos chegam, os visitantes
ativos nos últimos 5 minutos, os registros de presença, o total de eventos, a
contagem por categoria e origem e o atraso do último evento.

Com o broker de pé, sirva a pasta e abra no navegador:

```bash
cd painel_tempo_real
python -m http.server 8099
```

Abra `http://127.0.0.1:8099/index.html`, informe o usuário e a senha do
`MQTT_USER` e `MQTT_PASSWORD` do `.env` e clique em Conectar. As credenciais
ficam só na página e não são gravadas. Com o sensor publicando, os números
mudam na hora. A página carrega a biblioteca MQTT da internet, então precisa
de conexão.

A lógica das contagens fica em `contagem.js` e tem testes, que rodam com
Node 18 ou superior:

```bash
cd painel_tempo_real
node --test
```

Para medir a latência entre publicar e receber por WebSocket (limite de 3
segundos, RNF05), com `MQTT_USER` e `MQTT_PASSWORD` no ambiente:

```bash
cd backend
python medicao_latencia.py 200
```

## Estrutura do projeto

```
DSM_Conecta/
├── docker-compose.yml       # Sobe o Mosquitto e o banco
├── .env                     # Credenciais do banco (não versionado)
├── infra/mosquitto/         # Configuração e dados do Mosquitto
├── postgres/                # Dados e scripts de init do banco
├── backend/                 # Código Python (FastAPI + ingestor)
└── app/                     # Código Flutter
```

## Próximos passos

- [x] Serviço Python para consumir e validar as mensagens MQTT
- [x] Serviço de ingestão assíncrona gravando no PostgreSQL
- [ ] API FastAPI para as consultas
- [ ] App Flutter
- [ ] Scripts SQL das tabelas de telemetria
