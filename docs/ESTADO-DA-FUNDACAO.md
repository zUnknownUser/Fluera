# Fluera · Estado da fundação

Etapa 02 · 16/12/2026 · **Fundação implementada. Validação no Mac pendente.**

O backend foi executado com PostgreSQL real em ambiente isolado. O iOS recebeu um projeto nativo, composição, módulos e testes técnicos. A janela do aplicativo é intencionalmente vazia. Não existem funcionalidades, conteúdo ou regras de produto. A próxima etapa funcional depende de especificações novas.

## O que mudou e onde

A etapa anterior deixou configurações iOS, um transporte HTTP, versões iniciais das dependências, dois rascunhos SQL e arquivos de contêiner. O estado abaixo substitui aquele inventário. O nome Fluera já está aplicado ao projeto, ao aplicativo, aos testes, aos schemes, à configuração e à documentação.

| Área | Arquivos e diretórios | Entrega |
| --- | --- | --- |
| Raiz | [README](../README.md), [.gitignore](../.gitignore), [.gitattributes](../.gitattributes) | Início no Mac, exclusão de segredos e caches, finais de linha estáveis |
| iOS | [Fluera.xcodeproj](../ios/Fluera.xcodeproj), [Fluera](../ios/Fluera), [Config](../ios/Config) | iPhone iOS 17+, Swift 6 com concorrência estrita, Debug e Release, schemes compartilhados Fluera e FlueraIntegration |
| Módulos | [Package.swift](../ios/Learning/Package.swift), [LearningCore](../ios/Learning/Sources/LearningCore), [LearningData](../ios/Learning/Sources/LearningData) | Porta de diagnóstico e cliente HTTP reaproveitado. Sessão sob demanda, redirecionamentos recusados e retentativas limitadas a leituras |
| Testes iOS | [FlueraTests](../ios/FlueraTests), [testes do pacote](../ios/Learning/Tests), [verificador](../scripts/check_xcode.py) | 7 casos do pacote, 3 do host e 1 de integração optativa, aguardando execução no Mac |
| Servidor | [deps.edn](../api/deps.edn), [app](../api/src/app), [OpenAPI](../api/resources/openapi.json) | Ciclo de vida Integrant, Jetty, Ring, Reitit, Malli e BFF técnico com três rotas, logs estruturados e percentis |
| Banco | [Adaptadores](../api/src/app/infrastructure/database), [migrações](../api/resources/migrations), [SQL adiado](../api/deferred) | HikariCP, next.jdbc, comando de migração transacional com hash e trava concorrente. Só a tabela técnica `schema_migrations` é criada |
| Operação | [Dockerfile](../api/Dockerfile), [filtro](../api/Dockerfile.dockerignore), [Compose](../compose.yaml), [.env.example](../.env.example), [Railway](../api/railway.toml) | Contexto independente em `api/`, banco de testes em rede isolada, configuração de pré-deploy e limites de JVM |
| Testes do servidor | [clojure.test](../api/test), [medidor de carga](../scripts/load.py), [suíte do medidor](../scripts/test_load.py) | Contrato HTTP, erros, ciclo de vida, concorrência, migrações, PostgreSQL, carga e falhas do cliente de medição |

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

## Medição de referência

Execução final em 16/12/2026 às 23:59 UTC, Windows x64 build 26300, 8 processadores lógicos expostos, Python 3.10.11, Java 17, fontes desta etapa, sem Docker. PostgreSQL local com dados técnicos apenas, pool de 0 a 5 conexões, até 32 threads no servidor. Um processo da API, quatro clientes concorrentes em HTTP/1.1 com reuso de conexões. Para cada rota, 100 chamadas de aquecimento seguidas de 500 medidas. As três rotas foram medidas em sequência. Percentis em milissegundos por posição superior.

| Rota | Sucessos medidos | p50 cliente | p95 cliente | p99 cliente | p95 interno |
| --- | ---: | ---: | ---: | ---: | ---: |
| `/health` | 500/500 | 1,282 | 2,231 | 3,148 | 0,228 |
| `/ready` | 500/500 | 1,747 | 3,671 | 5,455 | 1,592 |
| `/v1/system/info` | 500/500 | 0,775 | 1,290 | 1,937 | 0,100 |

O cliente mediu até a leitura do corpo. O servidor usou `METRICS_WINDOW=500` e emitiu a cada 100 chamadas. A última janela de `/ready` antes de parar o PostgreSQL registrou p95 de 1,200 ms em acesso ao banco, 0,772 ms na aquisição, 0,587 ms na consulta e 0,291 ms no restante do processamento. Percentis de etapas diferentes não são aditivos. O [roteiro de carga](RAILWAY.md) permite repetir o ensaio. Em Compose, o healthcheck também acessa `/ready` e pode aparecer na janela interna.

A amostra é curta, local e limitada a rotas técnicas. Ela não mede tráfego real de produção, desempenho do aplicativo, iPhone, Docker ou Railway. Não há meta de produto validada.

## Pendências e riscos para a próxima etapa

1. **Maior risco aberto** — a compilação e a execução dos testes Swift no Xcode ainda não ocorreram. No Mac, valide Debug e Release do pacote, build do host, testes de composição e o scheme `FlueraIntegration`. A integração completa iOS → API → PostgreSQL permanece pendente. Siga [Xcode](XCODE.md).
2. Execute as imagens no Mac e repita os testes com Java 21 e Docker, inclusive migração, disponibilidade e encerramento. Limites de memória e threads são valores iniciais. O teste no Windows validou os fontes e o PostgreSQL diretamente.
3. A configuração de deploy segue sem publicação. Segundo a [documentação do Railway](https://docs.railway.com/infrastructure-as-code), serviços novos não aceitam `railway.toml` e a leitura legada termina em 01/01/2027. Para um serviço novo, consulte o [guia pelo painel](RAILWAY.md).
4. Revise [arquitetura](ARQUITETURA-BACKEND.md), [decisões](DECISOES-ARQUITETURAIS.md) e [banco](BANCO.md) antes de introduzir qualquer módulo. Os arquivos em `api/deferred/` são rascunhos históricos excluídos do fluxo ativo. Não há autorização funcional implícita para aplicá-los.

A fundação está disponível para revisão técnica no Mac. Não houve build local da imagem, build iOS, assinatura, deploy ou publicação em loja.
