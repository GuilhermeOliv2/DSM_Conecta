# DSM Conecta

[Baixar APK para Android](./app-release.apk)

Aplicativo de divulgação do curso de **Desenvolvimento de Software Multiplataforma (DSM)** da FATEC.

No app, o visitante conhece o curso, consulta a matriz curricular e acompanha os eventos. A coordenação acessa um painel com as métricas de uso, coletadas de forma anônima e só com o consentimento do visitante.

## O que tem no app

| Aba | O que mostra |
| :--- | :--- |
| **Início** | Apresentação do curso e destaques |
| **Cursos** | Disciplinas de cada semestre; toque em uma para ver a descrição e o que se aprende nela |
| **Eventos** | Próximos eventos, prazos e processos seletivos |
| **Painel** | Área da coordenação, com login, métricas de acesso e dados dos sensores |

No ícone de engrenagem do topo fica a tela **Privacidade e sensores**, onde o visitante autoriza ou revoga o envio de localização aproximada, luminosidade e movimento. Sem essa autorização, nada é enviado.

## Como rodar

### 1. Instalar os programas

- [Git](https://git-scm.com/)
- [Docker Desktop](https://www.docker.com/products/docker-desktop/)
- [Flutter](https://docs.flutter.dev/get-started/install)

O Docker Desktop precisa estar aberto antes do passo 4.

### 2. Baixar o projeto

```powershell
git clone https://github.com/GuilhermeOliv2/DSM_Conecta.git
cd DSM_Conecta
```

### 3. Criar o arquivo `.env`

Copie o modelo:

```powershell
Copy-Item .env.example .env
```

Abra o `.env` e preencha os campos vazios com valores à sua escolha:

| Campo | Para que serve |
| :--- | :--- |
| `POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_DB` | Usuário, senha e nome do banco de dados |
| `MQTT_USER`, `MQTT_PASSWORD` | Usuário e senha do broker que recebe os dados do app |
| `API_ADMIN_USERNAME`, `API_ADMIN_PASSWORD` | Login da coordenação na aba **Painel** |
| `JWT_SECRET` | Texto aleatório com pelo menos 32 caracteres |

`MQTT_CLIENT_ID` pode ficar vazio. O `.env` não vai para o GitHub.

### 4. Subir o servidor

```powershell
docker compose up -d --build
```

Na primeira vez demora alguns minutos para baixar as imagens. A API usada pelo
app já está hospedada em <https://dsmconecta-delta.vercel.app>; para conferir
o servidor local do Docker, abra <http://127.0.0.1:8000/health>.

### 5. Abrir o app

Na raiz do projeto, cole o bloco inteiro:

```powershell
$cfg = Get-Content .env -Raw | ConvertFrom-StringData
Push-Location app/dsm_conecta
flutter run -d chrome --dart-define=MQTT_USER=$($cfg.MQTT_USER) --dart-define=MQTT_PASSWORD=$($cfg.MQTT_PASSWORD)
Pop-Location
```

A primeira linha lê o usuário e a senha do broker do `.env`, para não precisar digitá-los. O app usa a API hospedada por padrão. Para usar a API local em vez dela, acrescente `--dart-define=API_BASE_URL=http://127.0.0.1:8000` no Chrome ou Windows. Para fechar o app, aperte `q` no terminal; assim ele volta sozinho para a raiz do projeto. Para outras plataformas, troque `-d chrome`:

- **Windows:** `-d windows`
- **Emulador Android:** `-d emulator-5554` (veja o nome com `flutter devices`). Para API local, acrescente `--dart-define=API_BASE_URL=http://10.0.2.2:8000`; `--dart-define=MQTT_HOST=10.0.2.2` só é necessário se o broker MQTT estiver rodando na máquina local.

### 6. Usar

1. Navegue pelas abas **Início**, **Cursos** e **Eventos**.
2. Na engrenagem do topo, marque a autorização dos sensores para que o app comece a enviar dados.
3. Na aba **Painel**, clique em **Entrar no painel** e use o `API_ADMIN_USERNAME` e o `API_ADMIN_PASSWORD` do `.env`.

### Parar e voltar depois

| Ação | Comando |
| :--- | :--- |
| Parar o servidor (mantém os dados) | `docker compose stop` |
| Iniciar de novo | `docker compose start` |
| Apagar tudo e começar do zero | `docker compose down -v` |

## Problemas comuns

| Sintoma | O que fazer |
| :--- | :--- |
| `docker compose` falha dizendo que não encontra o Docker | Abra o Docker Desktop e espere ele terminar de iniciar |
| O app mostra erro ao carregar o conteúdo | Confira <https://dsmconecta-delta.vercel.app/health>; se estiver usando a API local, confira <http://127.0.0.1:8000/health> |
| Erro de autorização ao enviar dados dos sensores | O app foi aberto sem o usuário e a senha do broker; rode o passo 5 de novo |
| Login do painel recusado | Use exatamente o `API_ADMIN_USERNAME` e o `API_ADMIN_PASSWORD` do `.env` |
| "Estrutura do banco incompleta" ou "Nenhum destaque por enquanto" | O banco foi criado por uma versão antiga do projeto; veja abaixo |

### Banco criado por uma versão antiga

O Docker só cria as tabelas e os destaques de exemplo quando o banco é criado pela primeira vez. Se você já tinha rodado o projeto antes, aplique os scripts no banco existente, sem perder dados. Os comandos precisam ser rodados na raiz do projeto; se o terminal estiver em `app/dsm_conecta`, volte antes com `cd ..\..`.

```powershell
docker cp postgres/init/. dsm_conecta_db:/tmp/init
docker exec dsm_conecta_db sh -c 'for f in /tmp/init/*.sql; do psql -q -U "$POSTGRES_USER" -d "$POSTGRES_DB" -f "$f"; done'
```

Pode rodar mais de uma vez sem problema. Depois, reabra o app.

## Para quem vai desenvolver

Serviços, testes, ensaios dos requisitos não funcionais e o funcionamento interno estão em [docs/desenvolvimento.md](docs/desenvolvimento.md). A documentação interativa da API fica em <http://127.0.0.1:8000/docs> com o servidor rodando.

## Publicar a API na Vercel

A raiz do repositório já contém a entrada FastAPI e a configuração da Vercel.
O deploy publica somente a API; o PostgreSQL precisa estar hospedado em um
serviço acessível pela internet, e o broker/ingestor MQTT do Docker Compose
continua sendo um serviço separado.

Configure no projeto da Vercel, em **Settings → Environment Variables**:

- `POSTGRES_HOST`, `POSTGRES_PORT`, `POSTGRES_DB`, `POSTGRES_USER` e
  `POSTGRES_PASSWORD`, usando os dados do banco externo.
- `API_ADMIN_USERNAME`, `API_ADMIN_PASSWORD` e `JWT_SECRET` (com pelo menos
  32 bytes).
- `API_CORS_ORIGINS` com a origem exata do app web em produção. Se não for
  definida, a API usa `CORS_ALLOWED_ORIGINS`.
- Opcionalmente, `JWT_EXPIRE_MINUTES` e `ANALYSIS_SIGMA_THRESHOLD`.

O arquivo `.env` local não é enviado automaticamente para a Vercel. Cadastre
os valores diretamente nas variáveis do projeto e não use `localhost` como
`POSTGRES_HOST`.

Na raiz do repositório, vincule o projeto e faça o deploy de produção:

```powershell
npm install --global vercel
vercel login
vercel
vercel --prod
```

Não é necessário definir um Build Command personalizado: `vercel --prod`
instala as dependências e constrói a função automaticamente. Para executar a
etapa de build separadamente antes do deploy:

```powershell
vercel build
vercel deploy --prebuilt --prod
```

O endpoint WebSocket `/api/v1/ws/metrics` requer o Fluid Compute habilitado na
Vercel (suporte em beta).
