# Fluera · Histórico da fundação

**Etapa 02 · 16/12/2026.** Este registro reúne os ensaios locais anteriores ao CRUD de conta. Para a entrega em `master`, a migração 002 no Railway e o iOS ainda local, consulte [Continuação](CONTINUACAO.md).

## Escopo dos ensaios

Naquela etapa, a integração iOS → API → PostgreSQL exercitou as rotas de diagnóstico. A primeira interface de login substituiu a janela vazia e os botões da Apple e do Google exibiam apenas um aviso local. Os ensaios não comprovaram autenticação de usuários.

| Área | O que existia na etapa 02 |
| --- | --- |
| App | Swift 6, iPhone com iOS 17+, configurações Debug e Release, schemes Fluera e FlueraIntegration |
| Pacote Swift | `LearningCore` e `LearningData`, porta de diagnóstico, sessão sob demanda, recusa de redirecionamentos e retentativas limitadas a leituras |
| Servidor | Integrant, Jetty, Ring, Reitit, Malli, três rotas técnicas, logs estruturados e percentis |
| Banco | HikariCP, next.jdbc, migração 001 com histórico transacional e trava concorrente. Na época, o banco de teste continha apenas `schema_migrations` |
| Operação | Dockerfile com contexto em `api/`, Compose, banco isolado de testes, medidor de carga e testes de recuperação |

## Verificações concluídas no Windows

O Docker Desktop estava sem serviço ativo. Foram usados o JDK Temurin 17.0.20, a resolução do `deps.edn` pelas ferramentas Clojure CLI em diretório temporário, Clojure 1.12.8 e PostgreSQL 16.16 portátil do [projeto Zonky](https://github.com/zonkyio/embedded-postgres-binaries). Os comandos JVM foram executados via `clojure.main` com os namespaces dos aliases. O banco de testes temporário escutou somente no loopback. Nenhum recurso de nuvem foi criado.

| Verificação | Resultado |
| --- | --- |
| `app.runner`, equivalente a `clojure -M:test` | 15 testes, 127 asserções, zero falhas e erros |
| `app.runner integration`, equivalente a `clojure -M:integration` | 5 testes, 25 asserções, zero falhas e erros |
| `app.migrate` duas vezes em banco limpo | Primeira execução aplicou 1 migração e a segunda aplicou 0 |
| Jetty com banco desligado e religado | `/health` permaneceu 200 e `/ready` retornou 503, depois 200 com a mesma API |
| Encerramento | Hook registrou `system.stopped` e o PostgreSQL temporário foi encerrado |
| `python -B -m unittest discover -s scripts -p test_load.py -v` | 5 testes aprovados |
| `docker compose config --quiet` e perfil `test` | Duas configurações válidas. TOML lido pelo parser local |
| `plutil -lint` e `scripts/check_xcode.py` | Projeto e três arquivos de configuração válidos. 43 objetos PBX, referências, dois targets, produtos do pacote e dois schemes verificados |

A rodada inicial detectou aceitação de quebra de linha ao fim de um ID e mistura de linhas de log sob concorrência. O padrão passou a exigir o fim absoluto da string. Cada evento agora escreve uma linha completa sob bloqueio. A rodada final validou a leitura JSON e 1.803 IDs distintos, incluindo três chamadas do teste de recuperação. Um primeiro ensaio de reinício ficou aguardando os canais de saída do processo auxiliar no Windows. O ensaio repetido com esses canais separados terminou e confirmou a recuperação.

### Medição de referência no Windows

Execução final em 16/12/2026 às 23:59 UTC, Windows x64 build 26300, 8 processadores lógicos expostos, Python 3.10.11, Java 17, fontes desta etapa, sem Docker. PostgreSQL local com dados técnicos apenas, pool de 0 a 5 conexões, até 32 threads no servidor. Um processo da API, quatro clientes concorrentes em HTTP/1.1 com reuso de conexões. Para cada rota, 100 chamadas de aquecimento seguidas de 500 medidas. As três rotas foram medidas em sequência. Percentis em milissegundos por posição superior.

| Rota | Sucessos medidos | p50 cliente | p95 cliente | p99 cliente | p95 interno |
| --- | ---: | ---: | ---: | ---: | ---: |
| `/health` | 500/500 | 1,282 | 2,231 | 3,148 | 0,228 |
| `/ready` | 500/500 | 1,747 | 3,671 | 5,455 | 1,592 |
| `/v1/system/info` | 500/500 | 0,775 | 1,290 | 1,937 | 0,100 |

O cliente mediu até a leitura do corpo. O servidor usou `METRICS_WINDOW=500` e emitiu a cada 100 chamadas. A última janela de `/ready` antes de parar o PostgreSQL registrou p95 de 1,200 ms em acesso ao banco, 0,772 ms na aquisição, 0,587 ms na consulta e 0,291 ms no restante do processamento. Percentis de etapas diferentes não são aditivos. O [roteiro de carga](RAILWAY.md) permite repetir o ensaio. Em Compose, o healthcheck também acessa `/ready` e pode aparecer na janela interna.

A amostra é curta, local e limitada a rotas técnicas. Ela não mede tráfego real de produção, desempenho do aplicativo, iPhone, Docker ou Railway. Não há meta de produto validada.

## Validação do iOS no Mac

Em 16/12/2026, sobre `master` em `dd5670c`, foram usados macOS 27.2.1 arm64, Xcode 27.0 beta (27A5252f), Swift 6.4 e um iPhone 17 simulado com iOS 27.0. Consulte o [guia de execução](XCODE.md).

- No pacote `Learning`, os sete testes XCTest passaram em Debug e os mesmos sete passaram em Release. O Xcode resolveu o pacote local e reconheceu os dois schemes. O projeto e os três arquivos de configuração passaram no `plutil`.
- Com a primeira versão local da interface, o scheme `FlueraIntegration` registrou quatro testes aprovados, zero falhas e zero ignorados. O caso `ServiceIntegrationTests.testRunningAPIAndDatabase` passou em 0,643 s. O log da API registrou três respostas 200 com IDs distintos e consulta ao banco em `/ready`. As tentativas iniciais ficaram suspensas na conexão do depurador do simulador. Foi preciso retomar o processo de teste suspenso. O resultado foi confirmado no `.xcresult`.
- Durante a validação, alterações locais no Xcode adicionaram Firebase, Google Sign-In, configuração de retorno em Debug e inicialização no app. Essas alterações foram preservadas. O build Debug com elas compilou. O teste de integração técnica acima antecedeu essas alterações e não valida provedores de identidade.

## Validação do backend no Mac

Em 16/12/2026, o Compose executou as imagens construídas localmente a partir da revisão `dd5670c` em um projeto temporário. Ambiente de teste com macOS 27.2.1 arm64, Apple M5 (Mac17,3), Docker Engine 29.7.2, Compose v5.4.0, Temurin 21.0.13.1+2, PostgreSQL 16.16 e Python 3.12.14. A suíte de integração usou o banco separado `tutor_test`, em memória e sem porta publicada no host.

| Verificação | Resultado |
| --- | --- |
| Serviço `unit` | 15 testes, 127 asserções, zero falhas e erros |
| Serviço `integration` | 5 testes, 25 asserções, zero falhas e erros |
| Suíte do medidor (`scripts/test_load.py`) | 5 testes aprovados |
| Migração e histórico | A primeira execução aplicou a versão 1 e a segunda aplicou 0 migrações. A única tabela no schema `public` era `schema_migrations`, com o registro `001_schema_migrations.sql` |
| Recuperação do PostgreSQL | Com o banco parado, `/health` retornou 200 e `/ready` retornou 503 com `not_ready`. Após religar o banco, `/ready` voltou a 200 sem reiniciar a API |
| Encerramento | A API emitiu `system.stopped` e os serviços do projeto Compose temporário foram encerrados |

### Medição local com Docker

Em 16/12/2026 às 20h15 de Manaus, a máquina virtual do Docker expunha 10 CPUs e 8.124.516 KiB de memória. A API tinha limite de 768 MiB, sem cota adicional de CPU, até 32 threads e pool de 0 a 5 conexões. O banco continha apenas o histórico técnico. O [ensaio local](RAILWAY.md#medir-latência-no-mac) usou quatro clientes HTTP/1.1 com reuso de conexões. As rotas foram medidas em sequência. Cada rota teve 100 sucessos no aquecimento e 500 na amostra. Percentis em milissegundos.

| Rota | Sucessos medidos | p50 cliente | p95 cliente | p99 cliente | p95 interno |
| --- | ---: | ---: | ---: | ---: | ---: |
| `/health` | 500/500 | 0,882 | 1,598 | 2,413 | 0,256 |
| `/ready` | 500/500 | 0,791 | 1,660 | 2,126 | 0,625 |
| `/v1/system/info` | 500/500 | 0,594 | 0,937 | 1,423 | 0,079 |

O cliente excluiu o aquecimento. O p95 interno vem da última janela emitida por rota, com 600 chamadas incluindo aquecimento e requisições anteriores. Em `/ready`, essa janela incluiu as sondas do Compose e o único 503 provocado pelo teste de recuperação. Nela, o p95 foi de 0,494 ms no acesso ao banco, 0,134 ms na aquisição, 0,401 ms na consulta e 0,152 ms no restante do processamento. As diferenças de ambiente e de janela limitam a comparação com o Windows. Os limites de memória e threads continuam sendo valores iniciais para ensaios locais.

## Como interpretar os resultados

Os totais de testes, as versões do banco e as medições acima pertencem aos ambientes e revisões indicados. Os quatro testes do scheme de integração no Mac são evidência histórica da comunicação técnica local. A rodada posterior de `xcodebuild test` foi interrompida.

O estado atual está em [Continuação](CONTINUACAO.md). Os registros de aplicação da migração 002 estão no [guia do banco](BANCO.md#versão-2-confirmada-no-railway).
