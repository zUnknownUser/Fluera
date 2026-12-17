# Arquitetura do backend · Etapa 02

O Fluera tem um processo HTTP, um banco PostgreSQL e um comando separado de migração. A interface pública contém somente três verificações técnicas. O cliente iOS tem seu próprio ciclo de vida e pode iniciar sem qualquer comunicação de rede.

## Caminho de uma requisição

```mermaid
flowchart TD
    A["iOS ou cliente HTTP"] --> B["Jetty · adaptador Ring"]
    B --> C["Identificação e relógio monotônico"]
    C --> D["Tratamento de erro e validação da entrada"]
    D --> E["Reitit · escolha da rota"]
    E -->|"/health ou /v1/system/info"| H["Função pura do BFF"]
    E -->|"/ready"| F["Função probe! injetada"]
    F --> G["HikariCP → next.jdbc → SELECT 1"]
    G --> H
    H --> I["Malli · validação de saída"]
    I --> J["JSON e X-Request-Id"]
    J --> K["Registro estruturado e janela de latência"]
    K --> A
```

1. O [ponto de entrada](../api/src/app/main.clj) lê o ambiente. [system.clj](../api/src/app/system.clj) injeta o pool, as funções de acesso e a saída de logs. O Integrant inicia os componentes segundo as referências entre eles. Um erro de inicialização libera os componentes já abertos.
2. O [middleware](../api/src/app/infrastructure/http/middleware.clj) aceita um identificador técnico válido ou gera um UUID e captura o instante inicial. Um ID com caracteres de controle é substituído. O corpo tem limite tanto para tamanhos declarados quanto para fluxos de tamanho desconhecido. Para o contrato atual, qualquer corpo não vazio é inválido.
3. O [roteador](../api/src/app/infrastructure/http/routes.clj) conhece a lista de operações. `/health` e `/v1/system/info` dependem somente do processo. Em `/ready` o adaptador de entrada chama uma função sem argumentos, captura a amostra do pool e fornece ao BFF apenas a disponibilidade. Uma indisponibilidade de SQL leva a 503. Uma falha inesperada no código leva a 500.
4. O [BFF](../api/src/app/bff/system.clj) devolve valores imutáveis compatíveis com o iPhone. O [contrato](../api/src/app/infrastructure/http/contract.clj) usa validadores Malli construídos ao carregar o namespace. Uma chave de saída não prevista causa erro controlado. O JSON é serializado na borda.
5. A resposta recebe cabeçalhos de correlação e cache. A telemetria registra somente campos técnicos declarados, com a categoria `unmatched` para caminhos desconhecidos. URLs arbitrárias, identificadores de usuário, consultas, corpos e mensagens de exceção ficam fora do log da aplicação.

## Regras de dependência

| Local em `api/src/app/` | Responsabilidade | Limite |
| --- | --- | --- |
| `main.clj` e `system.clj` | Composição, startup, injeção e encerramento | Único ponto do servidor que combina o adaptador HTTP com o pool concreto |
| `config/environment.clj` | Leitura e validação de valores passados como mapa | Sem acesso a variáveis globais no núcleo |
| `infrastructure/http/` | Ring, Reitit, validação e serialização | Invoca funções injetadas. Nunca executa SQL |
| `infrastructure/database/` | PostgreSQL, configuração de conexão, transações, locks e migrações | Sem conhecimento de Ring ou modelos Swift |
| `infrastructure/observability/` | Eventos JSON em UTC, percentis e janelas limitadas | Sem dependência de banco ou contrato de produto |
| `bff/system.clj` | Projeção técnica para o protocolo público | Dados simples, sem relógio, HTTP, JDBC ou estado global |
| `migrate.clj` | Comando de migração e código de saída | Nunca abre o servidor HTTP |

A fronteira hexagonal atual é pequena. O servidor recebe `probe!`, `pool-stats` e `emit!` como funções. Os testes substituem esses efeitos e podem controlar o relógio e a geração de IDs. O cálculo de percentis e as projeções do BFF não realizam I/O. O estado mutável de medição fica na infraestrutura, limitado por rota e por processo. Não há domínio de aprendizagem nesta etapa.

## Operação e tempos

- `system.started` identifica a porta e `system.stopped` confirma o término do hook. No encerramento da JVM, Jetty recebe a solicitação de parada e aguarda a drenagem até o limite configurado. Só depois o Integrant fecha HikariCP. Quedas abruptas podem impedir o hook.
- `http.request` contém `requestId`, `route`, `status`, `timestamp` e `durationMs`. Esse tempo começa no middleware e termina depois da preparação do JSON. Exclui fila anterior ao Ring, escrita do próprio log, envio ao cliente e renderização. O cliente mede a viagem completa no [teste de carga](../scripts/load.py).
- Em `/ready`, `poolWaitMs` mede a obtenção de conexão, inclusive o custo de criar uma nova se necessário. `queryMs` mede a chamada JDBC ao PostgreSQL. `dbMs` é a soma desses dois tempos. O restante é `processingMs`, inclusive fechamento da conexão. Quando a aquisição falha, `queryMs` vale zero. A amostra do pool registra conexões ativas, ociosas, totais, máximo configurado e threads esperando.
- `db.slow` sinaliza uma consulta que alcançou `SLOW_DB_MS`. O único SQL de atendimento atual é a sonda de prontidão. Essa medição não intercepta automaticamente consultas futuras. Instrumente cada novo adaptador sem registrar SQL ou parâmetros.
- `http.latency` apresenta p50, p95 e p99 pelo método da posição superior, amostras e erros. Cada rota tem uma fila limitada. A ordenação ocorre em uma cópia, fora do bloqueio da fila. Há uma janela separada para rotas desconhecidas. Não agregue percentis de instâncias diferentes como se fossem medições individuais.
- As janelas são reiniciadas junto com o processo. O logger escreve uma linha por evento de forma sincronizada e não persiste dados no servidor. Uma saída lenta pode aumentar a latência observada pelo cliente. Bibliotecas podem emitir avisos próprios em stderr.

## Inclusão de módulos após aprovação funcional

1. Registrar o contrato aprovado e seus exemplos, os efeitos externos e os critérios de aceitação. Usar [OpenAPI](../api/resources/openapi.json) como ponto de revisão junto do cliente Swift.
2. Criar `app.modules.<nome>` somente quando houver código específico. Manter decisões de domínio em funções sobre valores imutáveis e chamar essas funções a partir de uma operação que recebe as dependências explicitamente. Extrair `app.shared` apenas quando mais de um módulo precisar da mesma semântica estável.
3. Implementar adaptadores próximos ao módulo. Compartilhar a gestão do pool. Manter transações curtas e não esperar HTTP externo com uma conexão ou lock em uso. Seguir o [procedimento de migração](BANCO.md) se houver persistência aprovada.
4. Projetar o resultado para o BFF sem expor tabelas. Adicionar rota, esquema de saída, validação da entrada específica, limite e tratamento de falhas. O middleware atual restringe o contrato a GET sem corpo. Qualquer ampliação de métodos deve ser explícita por rota.
5. Injetar dependências no sistema, criar testes de função pura, contrato, integração e falhas, e registrar a latência após aquecimento. Rodar a [suíte do backend](../api/README.md) e, quando o cliente mudar, o [scheme de integração](XCODE.md).

Veja também as [decisões técnicas](DECISOES-ARQUITETURAIS.md) e a [operação no Railway](RAILWAY.md).
