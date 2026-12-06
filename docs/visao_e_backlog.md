**Documento de visão e backlog \- DSM conecta** 

**1.Visão geral do produto**

O DSM Conecta é a plataforma oficial do curso de Desenvolvimento de Software Multiplataforma da FATEC Zona Sul, projetada para conectar futuros alunos, estudantes e a coordenação em um único ecossistema digital. O aplicativo simplifica o acesso a informações essenciais do curso como apresentação institucional, formas de ingresso e matriz curricular detalhada, destaca as competências técnicas adquiridas pelos alunos através de uma vitrine de projetos e depoimentos reais, e mantém a comunidade informada com a agenda de eventos e prazos do processo seletivo, além de oferecer um canal direto de comunicação e tirar-dúvidas com a coordenação.

**2.Fora de Escopo**

* Não haverá integração com o sistema acadêmico da Fatec nem com o sistema de inscrição do processo seletivo/vestibular.   
* Não será realizada a publicação do app na Google Play Store ou App Store, por depender de contas institucionais.   
* Não haverá aquisição, montagem ou instalação de hardware/placas físicas de sensores (a telemetria utiliza os sensores nativos dos aparelhos dos visitantes e nós de sensoriamento simulados).   
* O aplicativo será gerado a partir de código único em Flutter para Android, Web e Desktop, ficando o iOS de fora devido à necessidade de infraestrutura proprietária de compilação.   
* Não será feito nenhum cadastro coletando dados pessoais identificáveis dos visitantes, mantendo a identificação exclusivamente por ID aleatório de sessão (em conformidade com a LGPD). 

**3\. Requisitos Funcionais**	

| ID | Descrição do Requisito | Prioridade | Status | Comentários | Iteração Prevista |
| ----- | ----- | :---: | :---: | ----- | :---: |
| RF01 | Exibir a apresentação institucional do curso | alta | Em Desenvolvimento |  | Iteração 5 |
| RF02 | Disponibilizar matriz curricular com a descrição resumida | alta | Em Desenvolvimento |  | Iteração 5 |
| RF03 | Apresentar vitrine de projetos desenvolvidos pelos estudantes | média | Em Desenvolvimento |  | Iteração 5 |
| RF04 | Exibir depoimentos de estudantes e egressos | média | Em Desenvolvimento |  | Iteração 5 |
| RF05 | Apresentar a agenda de eventos, prazos e etapas do processo seletivo | alta | Em Desenvolvimento |  | Iteração 5 |
| RF06 | Disponibilizar canal de dúvidas | alta | Em Desenvolvimento |  | Iteração 5 |
| RF07 | Permitir o compartilhamento de conteúdos do aplicativo | baixa | Não Iniciado |  | Iteração 5 |
| RF08 | Operar com o conteúdo armazenado localmente quando não houver conexão de rede. | média | Não Iniciado |  | Iteração 5 |
| RF09 | Permitir que o visitante responda ao questionário de afinidade vocacional | baixa | Não Iniciado |  | Iteração 5 |
| RF10 | Registrar a presença do visitante em evento de divulgação por leitura de código QR. | média | Não Iniciado |  | Iteração 5 |
| RF11 | Registrar a presença por proximidade geográfica | baixa | Não Iniciado |  | Iteração 5 |
| RF12 | Apresentar ao visitante o histórico das próprias interações | baixa | Não Iniciado |  | Iteração 5 |
| RF13 | Publicar cada interação relevante do aplicativo como mensagem em tópico do broker de mensageria. | média | Em Desenvolvimento | O `TelemetryService` do Flutter implementa publicação MQTT QoS 1, mas falta uma validação ponta a ponta iniciada por uma interação real do aplicativo. | Iteração 2 |
| RF14 | Coletar leituras dos sensores do dispositivo | média | Em Desenvolvimento | O app publica luminosidade e acelerômetro após consentimento, sem coordenadas. O backend atualmente exige latitude, longitude e precisão em eventos `sensor` do app e rejeita esse payload; alinhar o contrato com a política de privacidade antes de considerar a integração concluída. | Iteração 2 |
| RF15 | Receber leituras provenientes de nó sensor externo simulado | média | Concluído | O sensor simulado publica no broker e o consumidor MQTT recebe e valida as mensagens (PR #17). | Iteração 2 |
| RF16 | Validar o formato e a versão do esquema de cada mensagem recebida antes da persistência. | alta | Concluído | O validador verifica o esquema e o tópico antes de encaminhar a mensagem ao repositório; testes unitários cobrem a validação e o fluxo de ingestão. | Iteração 3 |
| RF17 | Descartar mensagens duplicadas ou malformadas | alta | Em Desenvolvimento | Mensagens malformadas são rejeitadas. O banco descarta repetições com o mesmo `event_id` e `occurred_at`; deduplicação global por `event_id` e ensaio com múltiplas instâncias ainda pendentes. | Iteração 3 |
| RF18 | Persistir as mensagens válidas na base de série temporal preservando o instante de origem. | alta | Em Desenvolvimento | O serviço grava em `telemetry_event` e preserva o instante em `occurred_at`; a leitura da API usa a mesma tabela. Falta revalidar a integração com PostgreSQL após a adaptação ao esquema final. | Iteração 3 |
| RF19 | Exibir, em tempo real, a contagem de visitantes ativos e de registros de presença por evento. | média | Concluído | A API agrega visitantes ativos e presenças por evento; o painel Flutter consulta métricas agregadas e atualiza o resumo em tempo real. O limite de latência continua avaliado pelo RNF05. | Iteração 4 |
| RF20 | Apresentar o ranking dos conteúdos mais acessados em janela deslizante configurável. | baixa | Concluído | API e painel apresentam ranking por `tela`/`screen`, com janela de 1 a 60 minutos e padrão de 5 minutos. | Iteração 4 |
| RF21 | Exibir a distribuição dos resultados do questionário de afinidade vocacional. | média | Concluído | API agrega perfis do payload (`profile`/`perfil`) e o painel apresenta a distribuição. | Iteração 4 |
| RF22 | Emitir alerta quando o volume de acessos ultrapassar o limiar estatístico definido para a janela corrente. | baixa | Concluído | API e painel sinalizam desvios acima do limiar configurado, usando os quatro intervalos anteriores como referência. | Iteração 4 |
| RF23 | Permitir a gestão do conteúdo do aplicativo, com inclusão, alteração e remoção por usuário autenticado. | alta | Não Iniciado |  | Iteração 5 |
| RF24 | Permitir a exportação dos dados agregados nos formatos CSV e JSON. | média | Não Iniciado |  | Iteração 6 |
| RF25 | Publicar painel público de métricas agregadas e anonimizadas, acessível sem autenticação. | baixa | Não Iniciado |  | Iteração 6 |

**4\. Requisitos Não Funcionais**

| ID | Descrição do Requisito | Prioridade | Status | Comentários | Iteração Prevista |
| ----- | ----- | ----- | :---: | ----- | :---: |
| RNF01 | O aplicativo cliente deve ser gerado para Android, navegador web e desktop com um unico codigo | alta | Em Desenvolvimento | Projeto Flutter do aplicativo criado em app/dsm_conecta; os builds das três plataformas ainda não foram verificados. | Iteração 5 |
| RNF02 | As interfaces de programação devem ser descritas em OpenAPI 3, e o transporte de telemetria deve seguir o protocolo MQTT na versão 3.1.1 ou superior. | alta | Concluído | Contrato estático em OpenAPI 3 documenta saúde, métricas, erros, autenticação e WebSocket; o FastAPI gera `/api/v1/openapi.json`. Rotas institucionais ainda planejadas foram identificadas no contrato como `planned`. MQTT 3.1.1+ permanece configurado no broker. | Iteração 4 |
| RNF03 | Os dados abertos devem ser publicados em formatos não proprietários, com dicionário de dados disponível. |   média | Não Iniciado |  | Iteração 6 |
| RNF04 | 95% das requisições à interface de programação devem ser respondidas em até 500 milissegundos sob carga nominal. | alta | Em Desenvolvimento | As medições anteriores não são consideradas validação do esquema final; repetir o ensaio e confirmar estabilidade do p95 abaixo de 500 ms. | Iteração 4 |
| RNF05 | Um evento publicado no broker deve estar visível no painel em tempo real em até 3 segundos | média | Em Desenvolvimento | Há medições históricas, mas a integração MQTT→PostgreSQL→API precisa ser repetida usando `telemetry_event` e o painel atual. | Iteração 4 |
| RNF06 | O sistema deve sustentar 1000 clientes conectados e 50 mensagens por segundo sem perda de mensagens em qualidade de serviço 1 | alta | Em Desenvolvimento | Existe resultado histórico de carga; repetir o ensaio e conferir a persistência no esquema final antes de considerar o requisito validado. | Iteração 6 |
| RNF07 | O serviço de ingestão deve permitir a execução de múltiplas instâncias simultâneas sem duplicação de registros | alta | Em Desenvolvimento | O banco evita conflito na chave composta `(event_id, occurred_at)`. Falta validar deduplicação global e execução simultânea de instâncias. | Iteração 3 |
| RNF08 | A base de dados deve manter o tempo de consulta dos painéis abaixo de 2 segundos com pelo menos um milhão de registros armazenados | alta | Em Desenvolvimento | O resultado anterior usou tabela temporária e esquema antigo; repetir o ensaio com `telemetry_event` e a consulta atual da API. | Iteração 3 |
| RNF09 | A ingestão de dados deve ser assíncrona e concorrente, com tratamento de contrapressão quando a taxa de chegada superar a de gravação | alta | Em Desenvolvimento | O serviço usa fila limitada e trabalhadores assíncronos; falta validar o comportamento de contrapressão sob carga. | Iteração 3 |
| RNF10 | O cliente deve permanecer alheio à localização física dos serviços consumidos, atendendo às transparências de acesso e de localização | baixa | Não Iniciado |  | Iteração 4 |
| RNF11 | A indisponibilidade temporária do broker não deve interromper o uso do aplicativo, que armazena os eventos localmente para envio posterior | média | Não Iniciado |  | Iteração 5 |
| RNF12 | O acesso administrativo deve exigir autenticação por token e trafegar sobre canal cifrado | alta | Em Desenvolvimento | Rotas administrativas REST e WebSocket exigem token Bearer por variável de ambiente. TLS deve ser terminado em proxy reverso na implantação; não é configurado pelo ambiente local. | Iteração 4 |
| RNF13 | Credenciais e segredos devem residir em variáveis de ambiente, nunca no repositório de código | alta | Concluído | O .env é ignorado pelo git e o .env.example lista apenas os nomes das variáveis. Credenciais do banco, broker e token administrativo são configurados pelo ambiente. | Iteração 4 |
| RNF14 | A coleta de dados deve ser precedida de consentimento explícito, informado e revogável, em conformidade com a Lei nº 13.709/2018 | alta | Em Desenvolvimento | O aplicativo tem tela de consentimento e a opção de cancelar um sensor, interrompendo o envio. A tela final ainda não existe (Ata 05). | Iteração 2 |
| RNF15 | A identificação do visitante deve ocorrer por identificador aleatório de sessão, sem vinculação a dado pessoal | alta | Não Iniciado |  | Iteração 2 |
| RNF16 | O painel público não deve exibir informação que permita a reidentificação de um visitante | alta | Não Iniciado |  | Iteração 5 |
| RNF17 | A cobertura de testes automatizados do back-end deve ser de no mínimo setenta por cento das linhas | média | Concluído | Cobertura atual do módulo de validação: 100%. O CI mede a cobertura e reprova abaixo de 70%. | Iteração 1 |
| RNF18 | A integração contínua deve impedir a incorporação de alterações com teste falhando | média | Concluído | Pipeline de CI em GitHub Actions e ramo principal protegido, exigindo os checks antes do merge. | Iteração 1 |
| RNF19 | A interface deve atender a requisitos básicos de acessibilidade, com contraste adequado, rótulos para leitores de tela e suporte ao aumento do tamanho de fonte | alta | Não Iniciado |  | Iteração 6 |
| RNF20 | Os dados brutos de telemetria devem ser retidos por noventa dias e os dados agregados por cinco anos | média | Não Iniciado |  | Iteração 3 |

**5\. Cronograma de Iterações**

| Iteração | Previsão de entrega | Objetivo e Entregáveis | Status | Comentarios |
| ----- | ----- | ----- | :---: | ----- |
| 0 | 14/09/2026 | Iniciação, levantamento de requisitos, arquitetura, contratos e ambiente docker compose | Concluída | Formalizada na Ata 01 (22/09/2026). |
| 1 | 28/09/2026 | Controle de versão, integração contínua e fundação da prática de testes | Concluída | Ramo principal protegido, pipeline de CI com análise estática (flake8) e cobertura mínima de 70%, e primeira suíte de testes com TDD. |
| 2 | 12/10/2026 | Broker de mensageria, produtores de dados e nó sensor simulado | Concluída | Entregue com atraso por e-mail, com a tag v0.3.0-iter2 (03/11/2026), conforme a Ata 05. |
| 3 | 26/10/2026 | Serviço de ingestão concorrente e persistência em série temporal | Em Andamento | A ingestão assíncrona e o esquema `telemetry_event` estão integrados no código. Falta revalidar gravação, consultas e ensaios de desempenho no esquema final. |
| 4 | 09/11/2026 | Interface de programação e motor de análise em tempo real | Em Andamento | API protegida, métricas agregadas, motor estatístico e WebSocket implementados. Ensaios de latência precisam ser repetidos após a adaptação ao esquema final; TLS depende de proxy na implantação. |
| 5 | 23/11/2026 | Aplicativo cliente nas três plataformas e painel administrativo | Não Iniciado |  |
| 6 | 07/12/2026 | Ensaio de carga, documentação final, ação de divulgação e apresentação pública | Não Iniciado |  |

