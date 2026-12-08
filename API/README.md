# API do DSM Conecta

## Estado desta entrega

Esta pasta contém a primeira implementação executável da API em FastAPI. A
API está versionada em `/api/v1`, gera documentação OpenAPI automaticamente
e usa o PostgreSQL/TimescaleDB do projeto para consultar métricas e persistir
conteúdo.

### Implementado

- `GET /health`, independente da disponibilidade do banco.
- OpenAPI 3 em `/openapi.json` e documentação interativa em `/docs`.
- Endpoint `POST /api/v1/auth/token`, com credenciais administrativas por
  variáveis de ambiente e emissão de token Bearer assinado em HS256.
- Consulta pública de conteúdo: `GET /api/v1/content` e
  `GET /api/v1/content/{content_id}`.
- Operações administrativas protegidas: `POST`, `PUT` e `DELETE` em
  `/api/v1/admin/content`.
- Resumo autenticado de visitantes ativos e eventos por categoria em
  `/api/v1/metrics/summary`.
- Ranking autenticado de telas/conteúdos acessados em
  `/api/v1/metrics/content-ranking`, usando `payload.tela` dos eventos de
  interação e janela configurável.
- Geração autenticada de imagens PNG para os gráficos de usuários ativos,
  plataformas e presença em eventos em `/api/v1/metrics/charts/{chart}`.
- Validação de entrada, respostas HTTP de autenticação/autorização e testes
  automatizados para saúde, OpenAPI, autenticação e consulta de conteúdo.
- Migração SQL própria para a tabela `app_content`.

Os endpoints de escrita e de métricas exigem `Authorization: Bearer <token>`.
O endpoint público de conteúdo retorna somente registros publicados. A API
não retorna identificadores de sessões nas métricas.

## Portas

| Serviço | Porta | Endereço local |
| --- | ---: | --- |
| API HTTP e WebSocket futuro | `8000` | `http://localhost:8000` |
| MQTT | `1883` | `localhost:1883` |
| MQTT sobre WebSocket | `9001` | `localhost:9001` |
| PostgreSQL/TimescaleDB | `5432` | `localhost:5432` |

O WebSocket da API ainda não foi implementado. A porta `9001` existente é
exclusivamente MQTT sobre WebSocket e não é o canal de métricas da API.

## Executar com Docker Compose

1. Se ainda não existir, copie `.env.example` para `.env` na raiz. Se já
   existir, preserve as credenciais existentes e acrescente as variáveis da
   API.
2. Preencha as credenciais do PostgreSQL e MQTT e configure:
   - `API_ADMIN_USERNAME`
   - `API_ADMIN_PASSWORD`
   - `JWT_SECRET`, com pelo menos 32 bytes aleatórios
3. Inicie os serviços:

   ```powershell
   docker compose up --build -d
   ```

4. Suba a API (ver "Executar localmente"). Ao iniciar, ela cria a tabela
   `app_content` se ainda não existir. Se a API subir antes do banco,
   reinicie a API.

5. Confira `http://localhost:8000/health` e abra
   `http://localhost:8000/docs`.

O banco também precisa ter as tabelas de telemetria descritas em
`postgres/init/query_serieTemporal.sql` para que as rotas de métricas
funcionem.

## Endpoints entregues

| Método | Caminho | Acesso | Descrição |
| --- | --- | --- | --- |
| `GET` | `/health` | público | Verifica se o processo HTTP está ativo. |
| `POST` | `/api/v1/auth/token` | credenciais no corpo JSON | Emite um token Bearer administrativo. |
| `POST` | `/api/v1/telemetry/session` | público | Cria sessão anônima com plataforma do dispositivo. |
| `POST` | `/api/v1/telemetry/session/consent` | Bearer da sessão | Registra ou revoga consentimento dos sensores. |
| `POST` | `/api/v1/telemetry/events/sensor` | Bearer da sessão + consentimento | Grava leitura autorizada com deduplicação. |
| `POST` | `/api/v1/telemetry/session/end` | Bearer da sessão | Encerra sessão e revoga consentimento ativo. |
| `GET` | `/api/v1/content` | público | Lista conteúdo publicado. |
| `GET` | `/api/v1/content/{content_id}` | público | Consulta conteúdo publicado por UUID. |
| `POST` | `/api/v1/admin/content` | Bearer | Cria conteúdo. |
| `PUT` | `/api/v1/admin/content/{content_id}` | Bearer | Atualiza conteúdo. |
| `DELETE` | `/api/v1/admin/content/{content_id}` | Bearer | Remove conteúdo. |
| `GET` | `/api/v1/course/curriculum` | público | Matriz curricular do DSM por semestre. |
| `GET` | `/api/v1/events` | público | Agenda publicada, com filtro opcional `category`. |
| `GET` | `/api/v1/metrics/summary` | Bearer | Conta visitantes ativos e eventos por categoria. |
| `GET` | `/api/v1/metrics/analysis` | Bearer | Ranking de telas, questionário, presenças e detecção de desvio estatístico. |
| `WS` | `/api/v1/ws/metrics?token=` | Bearer na URL ou no cabeçalho | Envia a análise a cada segundo. |
| `GET` | `/api/v1/metrics/dashboard` | Bearer | Retorna indicadores, eventos recentes e telas mais acessadas do app. |
| `GET` | `/api/v1/metrics/events-by-category` | Bearer | Retorna eventos agrupados por categoria. |
| `GET` | `/api/v1/metrics/content-ranking` | Bearer | Ranqueia telas pela chave `payload.tela`. |
| `GET` | `/api/v1/metrics/charts/{chart}` | Bearer | Gera PNGs a partir do banco: `active-users`, `platforms`, `event-presence` ou `sensor-readings`. |

As rotas `summary`, `events-by-category` e `content-ranking` aceitam
`window_minutes` (1 a 10080); o ranking também aceita `limit` (1 a 100).
`dashboard` e os gráficos aceitam `window_days` (1 a 90), padrão de 30 dias.
A autenticação usa `API_ADMIN_USERNAME`, `API_ADMIN_PASSWORD` e `JWT_SECRET`
configurados no ambiente.

Os indicadores e gráficos são calculados a partir de `visitor_session` e
`telemetry_event`; os eventos são filtrados para `origin = 'app'`. Quando não
há registros, a API retorna zero ou lista vazia e os gráficos indicam ausência
de dados, sem usar valores demonstrativos. A plataforma vem de
`visitor_session.platform`.

O Flutter cria uma sessão ao autorizar os sensores e envia leituras consentidas
diretamente à API no máximo uma vez por minuto. A sessão expira após dois
minutos sem leituras e é encerrada ao revogar o consentimento ou sair do app.
As leituras incluem localização aproximada, luminosidade e acelerômetro,
vinculadas ao consentimento e sujeitas à retenção de 90 dias.

Para permitir chamadas do Flutter Web, `http://localhost` e
`http://127.0.0.1` são aceitos em qualquer porta de desenvolvimento. Para
outras origens, configure `API_CORS_ORIGINS` com uma lista separada por
vírgulas contendo as origens exatas da aplicação. `CORS_ALLOWED_ORIGINS` é
mantida como nome legado se `API_CORS_ORIGINS` não estiver definido. Não use
`*` em produção. Clientes Android e iOS não dependem de CORS.

## Executar localmente

Com Python instalado, a partir da raiz do repositório:

```powershell
python -m pip install -r API/requirements.txt
python -m uvicorn API.main:app --env-file .env --host 127.0.0.1 --port 8000
```

A versão web do app pode chamar a API a partir de `localhost` ou
`127.0.0.1`, em qualquer porta. Para outros endereços, defina
`API_CORS_ORIGINS` com as origens separadas por vírgula.

O arquivo `.env` deve conter também `POSTGRES_HOST=127.0.0.1` e
`POSTGRES_PORT=5432`. No Compose, o host do banco é `postgres`.

O app usa `https://dsmconecta-delta.vercel.app` como endereço padrão da API.
Para sobrescrevê-lo, use `--dart-define=API_BASE_URL=<URL>`. Para um emulador
Android com API local, use `http://10.0.2.2:8000`; em dispositivo físico,
use o IP acessível da máquina que hospeda a API. Em produção, use HTTPS.

## Obter token

```powershell
Invoke-RestMethod `
  -Method Post `
  -Uri http://localhost:8000/api/v1/auth/token `
  -ContentType "application/json" `
  -Body '{"username":"<API_ADMIN_USERNAME>","password":"<API_ADMIN_PASSWORD>"}'
```

Use o valor `access_token` nas rotas administrativas:

```http
Authorization: Bearer <access_token>
```

## O que falta

1. **WebSocket de métricas:** implementar canal autenticado e publicação
   orientada a eventos. A API REST atual não recebe notificações em tempo real
   do ingestor.
2. **Métricas RF19–RF22 completas:** definir no contrato de evento o identificador
   de evento de presença e o formato do resultado do quiz; implementar totais
   por evento, distribuição do quiz e detecção estatística de alertas.
4. **Gestão de conteúdo vinculada ao painel:** definir perfis administrativos,
   trilha de auditoria e regras de autorização mais granulares.
5. **Segurança de produção:** TLS/WSS no proxy de entrada, rotação de chaves
   JWT, política de CORS e limitação de tentativas no endpoint de login.
6. **Desempenho e escala:** medir p95 de 500 ms sob carga nominal e validar
   consultas com o volume previsto; os requisitos de 1000 conexões e 50
   mensagens/s permanecem por validar.
7. **Validação do contrato:** `docs/openapi.json` é gerado a partir da
   aplicação e um teste compara os dois.
8. **Operação:** adicionar health check de dependências, logs estruturados e
   monitoramento de disponibilidade do banco.

## Testes

A partir da raiz, com as dependências instaladas:

```powershell
python -m pytest API/tests backend/tests
```

Para testar as entradas e saídas HTTP da API em execução, configure
`API_ADMIN_USERNAME` e `API_ADMIN_PASSWORD` no ambiente e execute:

```powershell
python API/test_api_endpoints.py
```

O script testa health check, OpenAPI, autenticação, conteúdo e métricas,
incluindo respostas de validação e falha de autenticação. Para o fluxo CRUD,
cria um conteúdo temporário e tenta removê-lo ao final. A API e o banco
precisam estar ativos, com a migração de conteúdo e o esquema de telemetria
aplicados.
