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

O arquivo `docker-compose.yml` sobe cinco serviços:

| Serviço | Container | Portas |
| :--- | :--- | :--- |
| Mosquitto (MQTT) | `mosquitto` | `1883` (MQTT), `9001` (WebSocket) |
| PostgreSQL/TimescaleDB | `dsm_conecta_db` | `5432` |
| API FastAPI e WebSocket | `dsm_conecta_api` | `8000` |
| Consumidor MQTT | `dsm_conecta_ingestor` | - |

### 1. Criar o arquivo `.env`

Na raiz do projeto, crie um arquivo `.env` com as credenciais do banco e do broker MQTT. Ele não é versionado (está no `.gitignore`). Use o `.env.example` como modelo.

```
POSTGRES_USER=seu_usuario
POSTGRES_PASSWORD=sua_senha
POSTGRES_DB=nome_do_banco
MQTT_USER=seu_usuario_mqtt
MQTT_PASSWORD=sua_senha_mqtt
ADMIN_API_TOKEN=gere-um-token-forte
ANALYSIS_SIGMA_THRESHOLD=2.0
```

O broker exige autenticação: ao subir, o container cria o arquivo de senhas a partir de `MQTT_USER` e `MQTT_PASSWORD`. Clientes sem usuário e senha são recusados.

### 2. Subir os containers

```bash
docker compose up -d
```

Na primeira vez o Docker baixa as imagens; depois é só iniciar. O `-d` deixa rodando em segundo plano. Na criação de um banco novo, o Docker executa os scripts SQL de `postgres/init`, incluindo as tabelas de telemetria e de conteúdo.

Se o diretório de dados do PostgreSQL já existia antes da criação desse script, aplique-o uma vez manualmente, a partir da raiz do repositório:

```powershell
Get-Content -Raw postgres/init/001_eventos_telemetria.sql |
  docker exec -i dsm_conecta_db psql -U seu_usuario -d nome_do_banco
```

Para bancos já existentes, aplique também a tabela usada pelos destaques da
tela inicial:

```powershell
Get-Content -Raw postgres/init/002_app_content.sql |
  docker exec -i dsm_conecta_db psql -U seu_usuario -d nome_do_banco
```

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

Os testes do backend — validação, ingestão, API e análise — ficam em `backend/tests/` e usam o [pytest](https://docs.pytest.org/). É necessário ter o Python 3 instalado.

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

## API de métricas e canal em tempo real

O backend oferece métricas REST protegidas por token e atualizações agregadas
por WebSocket. Configure as credenciais PostgreSQL usadas no `.env` e defina
um token administrativo forte no terminal:

```bash
$env:POSTGRES_USER = "seu_usuario"
$env:POSTGRES_PASSWORD = "sua_senha"
$env:POSTGRES_DB = "nome_do_banco"
$env:POSTGRES_HOST = "127.0.0.1"
$env:POSTGRES_PORT = "5432"
$env:ADMIN_API_TOKEN = "gere-um-token-forte"
$env:ANALYSIS_SIGMA_THRESHOLD = "2.0"
cd backend
python -m uvicorn ingestor.api:app --host 127.0.0.1 --port 8000
```

Documentação interativa: `http://127.0.0.1:8000/api/v1/docs`. As rotas `/api/v1/metrics/*` exigem `Authorization: Bearer <ADMIN_API_TOKEN>`. A janela aceita de 1 a 60 minutos e usa 5 minutos por padrão. O WebSocket em `/api/v1/ws/metrics` envia um resumo a cada segundo e também exige o token no cabeçalho `Authorization`.

No aplicativo Flutter, abra o destino **Painel**, informe o token administrativo e selecione uma janela de 1, 5, 15, 30 ou 60 minutos. O painel atualiza as métricas a cada 2 segundos e pode ser executado em Android, navegador ou desktop após definir `API_BASE_URL`:

```bash
flutter run -d windows --dart-define=API_BASE_URL=http://127.0.0.1:8000
flutter run -d chrome --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

As telas **Início**, **Cursos** e **Eventos** usam os endpoints públicos `GET /api/v1/content`, `GET /course/curriculum` e `GET /events` da API em `backend/ingestor/api.py`. Os destaques vêm da tabela `app_content`; a matriz curricular é servida pelo backend; a agenda retorna uma lista vazia até que eventos reais sejam cadastrados. Na tela **Cursos**, toque em uma disciplina para ver sua descrição e os principais tópicos, mantidos no arquivo local `app/dsm_conecta/assets/data/disciplinas.json`. Para executar as telas, inicie o backend e o app com `API_BASE_URL` apontando para a API:

```powershell
cd app/dsm_conecta
flutter run -d web-server --web-port 8080 `
  --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

Abra `http://localhost:8080` e selecione **Cursos** ou **Eventos**. No navegador, a API permite origens localhost em portas de desenvolvimento; para outros endereços, configure `CORS_ALLOWED_ORIGINS`. No emulador Android, use `API_BASE_URL=http://10.0.2.2:8000`; em dispositivo físico, use o IP da máquina que executa a API.

Para uma implantação acessível pela rede, substitua `127.0.0.1` pelo endereço HTTPS da API. O token deve ser informado manualmente na tela e não é persistido pelo aplicativo.

### Publicar telemetria pelo aplicativo

O aplicativo publica eventos de navegação ao abrir/trocar de tela. Após consentimento explícito, leituras de localização aproximada, luminosidade e acelerômetro são enviadas pelo MQTT, no máximo uma vez a cada 10 segundos. Eventos de sensor só são publicados quando latitude, longitude e precisão estão disponíveis, conforme o contrato do backend; revogar o consentimento interrompe a coleta e os envios. Os métodos de quiz e presença estão disponíveis no serviço de telemetria, mas só devem ser chamados por fluxos reais dessas funcionalidades.

Configure o endereço e as credenciais MQTT ao iniciar o app. Use a porta `1883` para Android/desktop e `9001` para WebSocket no navegador:

```bash
flutter run -d windows `
  --dart-define=API_BASE_URL=http://127.0.0.1:8000 `
  --dart-define=MQTT_HOST=127.0.0.1 `
  --dart-define=MQTT_PORT=1883 `
  --dart-define=MQTT_USER=seu_usuario_mqtt `
  --dart-define=MQTT_PASSWORD=sua_senha_mqtt

flutter run -d chrome `
  --dart-define=API_BASE_URL=http://127.0.0.1:8000 `
  --dart-define=MQTT_HOST=127.0.0.1 `
  --dart-define=MQTT_PORT=9001 `
  --dart-define=MQTT_USER=seu_usuario_mqtt `
  --dart-define=MQTT_PASSWORD=sua_senha_mqtt
```

No emulador Android, use `MQTT_HOST=10.0.2.2` para acessar o broker da máquina host. Em um aparelho físico, use o IP acessível da máquina que executa o broker. Credenciais de MQTT inseridas via `--dart-define` ficam embutidas no aplicativo compilado; essa configuração é adequada apenas para desenvolvimento controlado. Em produção, use credenciais limitadas por dispositivo/tópico ou um serviço autenticado de retransmissão, nunca reutilize a senha administrativa/API.

Na Web, o cliente usa `ws://` quando o app é servido por HTTP e `wss://` quando servido por HTTPS; nesse último caso, configure um proxy TLS para o listener WebSocket do Mosquitto.

O motor divide a janela em cinco intervalos iguais, calcula a média móvel e o desvio padrão dos quatro intervalos anteriores e sinaliza anomalia quando os acessos do intervalo atual excedem a média em mais de dois desvios padrão. A contagem de visitantes considera sessões distintas da origem `app` com atividade na janela; presenças da categoria `presenca` são totalizadas e agrupadas pelo `payload.event_id` (ou `payload.evento_id`). A distribuição do questionário reconhece `profile` ou `perfil` no payload, e o ranking de conteúdo reconhece `tela` ou `screen`.

## Ensaios dos requisitos não funcionais

Com o Docker Compose iniciado, execute o ensaio completo a partir da raiz:

```bash
python backend/ensaios_rnf.py
```

O relatório verifica:

- **RNF04:** p95 das requisições HTTP em até 500 ms.
- **RNF05:** publicação MQTT até persistência e consulta da API em até 3 segundos.
- **RNF06:** taxa nominal de 50 mensagens MQTT por segundo.
- **RNF08:** consulta de painel em menos de 2 segundos com uma carga temporária de um milhão de linhas.

Para separar os ensaios:

```bash
python backend/ensaios_rnf.py --skip-e2e --skip-load --skip-million
python backend/ensaios_rnf.py --skip-api --skip-load --skip-million
python backend/ensaios_rnf.py --skip-api --skip-e2e --skip-million --load-messages 50 --load-duration 10
python backend/ensaios_rnf.py --skip-api --skip-e2e --skip-load
```

Use `--requests`, `--concurrency`, `--load-messages` e `--load-duration` para ajustar o volume. Os resultados são exibidos em JSON e devem ser arquivados no relatório da entrega.

O token não substitui HTTPS: em ambientes acessíveis pela rede, termine TLS em um proxy reverso antes de expor a API. A configuração local acima limita a API à máquina local.

O contrato público está em `docs/openapi.yaml`. Ele separa claramente os endpoints implementados dos planejados e documenta autenticação Bearer, janela configurável, respostas 401/503 e o canal WebSocket. Configure as origens web no `.env` com `CORS_ALLOWED_ORIGINS`, separadas por vírgula. O FastAPI também disponibiliza o contrato gerado em `http://127.0.0.1:8000/api/v1/openapi.json` e a documentação em `/api/v1/docs`.

## Receber e persistir leituras via MQTT

O nó sensor publica eventos no tópico `dsm/prod/totem/sensor/contagem`. Eventos do aplicativo usam a hierarquia `dsm/<ambiente>/<origem>/<categoria>/<identificador>`. O consumidor assina `dsm/prod/+/+/+` e valida cada tópico antes da persistência. Com o banco e o broker iniciados, abra um terminal para o consumidor, configurando também as credenciais MQTT:

```powershell
cd backend
$env:MQTT_USER = "seu_usuario_mqtt"
$env:MQTT_PASSWORD = "sua_senha_mqtt"
$env:POSTGRES_USER = "seu_usuario"
$env:POSTGRES_PASSWORD = "sua_senha"
$env:POSTGRES_DB = "nome_do_banco"
python -m ingestor.mqtt_consumer
```

Em outro terminal, execute o nó sensor:

```powershell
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

O serviço valida o esquema e o tópico, encaminha as mensagens para uma fila
assíncrona e persiste eventos válidos em `telemetry_event`. A restrição do
banco descarta repetições com o mesmo `event_id` e `occurred_at`. Cada
publicação do sensor usa QoS 1 e retenção. O cliente também configura uma
mensagem de última vontade no tópico `dsm/prod/totem/sensor/status`.

Instâncias simultâneas do consumidor geram um identificador MQTT exclusivo por padrão. Para fixar um identificador em uma instância, defina `MQTT_CLIENT_ID`; não reutilize o mesmo valor em processos concorrentes.

## Serviço de ingestão (grava no PostgreSQL)

O serviço assina `dsm/prod/#` no broker, valida cada mensagem e grava as
válidas na tabela `telemetry_event` do PostgreSQL/TimescaleDB.

- **Repetidas:** o próprio banco descarta (`ON CONFLICT (event_id, occurred_at) DO NOTHING`) e o serviço registra no log.
- **Inválidas** (JSON quebrado, campo ausente, categoria ou origem fora da lista, tópico que não bate com a mensagem): vão para o log e não chegam ao banco.
- **Status** (tópicos terminados em `/status`): apenas registrados no log, pois não são eventos.
- **Falha do banco:** o serviço registra o erro e continua rodando.

Antes de rodar, é preciso:

1. Subir o broker e o banco: `docker compose up -d`.
2. O script `postgres/init/query_serieTemporal.sql` cria o esquema de série temporal em instalações novas.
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

- [x] Serviço Python para consumir e validar mensagens MQTT
- [x] Ingestão assíncrona com fila limitada e persistência PostgreSQL em `telemetry_event`
- [x] API FastAPI para métricas com autenticação Bearer
- [x] Motor analítico com janela deslizante, média móvel e detecção de desvios
- [x] Atualização das métricas via WebSocket
- [x] Painel Flutter com autenticação por token e atualização das métricas
- [ ] Build final e homologação nas três plataformas Flutter
- [x] SQL de inicialização da tabela de telemetria
