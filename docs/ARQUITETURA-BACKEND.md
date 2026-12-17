# Arquitetura do backend

O Fluera reúne diagnóstico, CRUD de conta e conversação em um processo HTTP. O PostgreSQL armazena os perfis e o histórico de migrações. O migrador é um comando separado. Consulte o [contrato da API](../api/README.md) e a [situação da entrega](CONTINUACAO.md).

## Conta autenticada

O recurso `/v1/account` atende GET, POST, PUT e DELETE. O servidor usa o UID obtido pela verificação do token Firebase para delimitar o perfil. A persistência usa SQL parametrizado e depende da [migração 002](BANCO.md), já aplicada no Railway. A exclusão pela API afeta o perfil PostgreSQL. A identidade Firebase e a autorização da Apple têm ciclos de vida próprios.

A recusa com 401 no Railway foi observada em GET sem token. Os testes locais de integração usaram um verificador simulado. O caminho com token real, o isolamento entre identidades e a recuperação de uma exclusão parcial ainda precisam de validação.

## Turno de conversação

1. O middleware limita o corpo, exige JSON bem formado e aplica o contrato do cenário. Conta e conversação compartilham a verificação de identidade em `infrastructure/http/authenticated.clj`.
2. Com o UID verificado, o adaptador verifica as [cotas por usuário e processo](../api/README.md#configuração-e-limites). Libera o bloqueio antes de chamar o provedor. Nenhuma conexão SQL é necessária.
3. O cliente HTTP, criado sob demanda, chama a Responses API da OpenAI sem redirecionamentos. O adaptador usa instruções fixas por variante e envia o histórico como entrada do usuário. Não encaminha segredos do app nem identificadores de conta. O servidor não aceita instruções, modelo ou endpoint configuráveis pelo cliente.
4. A resposta estruturada usa um schema derivado da definição Malli. O módulo valida o formato, as habilidades distintas e o índice do trecho antes de calcular a conclusão. Uma recusa ou falha não gera avaliação local. O servidor registra a duração e o status HTTP, sem transcrição nem resposta bruta.

O cliente reenvia a tentativa a cada turno, inclusive ao retomar um trecho. Assim, a operação dispensa armazenamento de diálogos e permite repetir um momento com o contexto anterior. Nenhuma migração é necessária. O resultado é orientativo porque o histórico é fornecido pelo cliente e o modelo interpreta o significado das falas.

## Voz de Maya

A [rota de voz](../api/README.md#voz-de-maya) recebe uma fala de cada vez. O servidor usa a mesma autenticação Firebase do turno. O Integrant fornece à voz um cliente HTTP, uma credencial e uma cota próprios. Cada chamada de síntese envia o texto em inglês para a ElevenLabs com a voz Lucy e o modelo escolhidos pelo servidor. O adaptador não segue redirecionamentos. A OpenAI continua responsável pelo diálogo e pela avaliação, mesmo se a síntese estiver indisponível.

A resposta da ElevenLabs contém PCM bruto. O adaptador exige HTTP 200 e tipo de mídia compatível. Controla o tamanho anunciado e o tamanho recebido em blocos, inclusive sem `Content-Length`. O servidor descarta dados vazios, amostras incompletas, corpos acima do limite ou falhas de transporte. O áudio válido ganha um cabeçalho WAV no servidor. O middleware valida a resposta binária e mantém os erros em JSON. A síntese não devolve transcrição para comparar com a legenda.

Em caso de falha após a autenticação, o servidor registra `voice.unavailable` com o identificador da requisição e uma categoria predefinida. O corpo de erro da ElevenLabs é descartado. O app recebe o erro padrão de indisponibilidade, sem dados do provedor. Consulte o [diagnóstico no Railway](RAILWAY.md#estado-do-serviço).

## Caminho de uma requisição de diagnóstico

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

1. O ponto de entrada (`main.clj`) lê o ambiente. `system.clj` injeta o pool, as funções de acesso e a saída de logs. O Integrant inicia os componentes segundo as referências entre eles. Um erro de inicialização libera os componentes já abertos.
2. O middleware (`infrastructure/http/middleware.clj`) aceita um identificador técnico válido ou gera um UUID e captura o instante inicial. Um ID com caracteres de controle é substituído. O corpo tem limite tanto para tamanhos declarados quanto para fluxos de tamanho desconhecido. Nas três sondas, qualquer corpo não vazio é inválido. O CRUD segue as regras de cada operação.
3. O roteador (`infrastructure/http/routes.clj`) conhece a lista de operações. `/health` e `/v1/system/info` dependem somente do processo. Em `/ready` o adaptador de entrada chama uma função sem argumentos, captura a amostra do pool e fornece ao BFF apenas a disponibilidade. Uma indisponibilidade de SQL leva a 503. Uma falha inesperada no código leva a 500.
4. O BFF (`bff/system.clj`) devolve valores imutáveis compatíveis com o iPhone. O contrato (`infrastructure/http/contract.clj`) usa validadores Malli construídos ao carregar o namespace. Uma chave de saída não prevista causa erro controlado. O JSON é serializado na borda.
5. A resposta recebe cabeçalhos de correlação e cache. A telemetria registra somente campos técnicos declarados, com a categoria `unmatched` para caminhos desconhecidos. URLs arbitrárias, identificadores de usuário, consultas, corpos e mensagens de exceção ficam fora do log da aplicação.

## Regras de dependência

| Local em `api/src/app/` | Responsabilidade | Limite |
| --- | --- | --- |
| `main.clj` e `system.clj` | Composição, startup, injeção e encerramento | Único ponto do servidor que combina o adaptador HTTP com o pool concreto |
| `config/environment.clj` | Leitura e validação de valores passados como mapa | Sem acesso a variáveis globais no núcleo |
| `infrastructure/http/` | Ring, Reitit, validação e serialização | Invoca funções injetadas. Nunca executa SQL |
| `modules/conversation.clj` | Validação do diálogo e critérios de conclusão | Funções puras sobre valores imutáveis |
| `infrastructure/openai.clj` e `infrastructure/conversation_quota.clj` | Solicitação estruturada e limites de uso | Cliente HTTP e contadores locais por instância, sem banco |
| `infrastructure/elevenlabs.clj` e `infrastructure/wav.clj` | Síntese de voz com Lucy e codificação WAV | Cliente e cota próprios, sem gravação em disco |
| `infrastructure/database/` | PostgreSQL, configuração de conexão, transações, locks e migrações | Sem conhecimento de Ring ou modelos Swift |
| `infrastructure/observability/` | Eventos JSON em UTC, percentis e janelas limitadas | Sem dependência de banco ou contrato de produto |
| `bff/system.clj` | Projeção técnica para o protocolo público | Dados simples, sem relógio, HTTP, JDBC ou estado global |
| `migrate.clj` | Comando de migração e código de saída | Nunca abre o servidor HTTP |

Para as sondas, o servidor recebe `probe!`, `pool-stats` e `emit!` como funções. Os testes substituem esses efeitos e podem controlar o relógio e a geração de IDs. O cálculo de percentis e as projeções do BFF não realizam I/O. O estado mutável de medição fica na infraestrutura, limitado por rota e por processo.

## Operação e tempos

- `system.started` identifica a porta e `system.stopped` confirma o término do hook. No encerramento da JVM, Jetty recebe a solicitação de parada e aguarda a drenagem até o limite configurado. Só depois o Integrant fecha HikariCP. Quedas abruptas podem impedir o hook.
- `http.request` contém `requestId`, `route`, `status`, `timestamp` e `durationMs`. Esse tempo começa no middleware e termina depois da preparação do JSON. Exclui fila anterior ao Ring, escrita do próprio log, envio ao cliente e renderização. O cliente mede a viagem completa no [teste de carga](RAILWAY.md#medir-latência-no-mac).
- `conversation.unavailable` registra um motivo fixo para falhas após a autenticação. Os valores são `not_configured` para credencial ausente, `provider_auth` para 401 ou 403 da OpenAI, `provider_limit` para 429 do provedor, `provider_error` para outras falhas da chamada e `invalid_output` para recusa ou avaliação inválida. Todos geram 503 no app. O limite local gera 429 e não inicia a chamada.
- Em `/ready`, `poolWaitMs` mede a obtenção de conexão, inclusive o custo de criar uma nova se necessário. `queryMs` mede a chamada JDBC ao PostgreSQL. `dbMs` é a soma desses dois tempos. O restante é `processingMs`, inclusive fechamento da conexão. Quando a aquisição falha, `queryMs` vale zero. A amostra do pool registra conexões ativas, ociosas, totais, máximo configurado e threads esperando.
- `db.slow` sinaliza uma consulta que alcançou `SLOW_DB_MS`. Os tempos da sonda de prontidão descrevem o custo de `SELECT 1`. Para avaliar o CRUD, meça as consultas de conta separadamente. Instrumente cada novo adaptador sem registrar SQL ou parâmetros.
- `http.latency` apresenta p50, p95 e p99 pelo método da posição superior, amostras e erros. Cada rota tem uma fila limitada. A ordenação ocorre em uma cópia, fora do bloqueio da fila. Há uma janela separada para rotas desconhecidas. Não agregue percentis de instâncias diferentes como se fossem medições individuais.
- As janelas são reiniciadas junto com o processo. O logger escreve uma linha por evento de forma sincronizada e não persiste dados no servidor. Uma saída lenta pode aumentar a latência observada pelo cliente. Bibliotecas podem emitir avisos próprios em stderr.

## Inclusão de módulos após aprovação funcional

1. Registrar o contrato aprovado e seus exemplos, os efeitos externos e os critérios de aceitação. Usar o contrato OpenAPI (`api/resources/openapi.json`) como ponto de revisão junto do cliente Swift.
2. Criar `app.modules.<nome>` somente quando houver código específico. Manter decisões de domínio em funções sobre valores imutáveis e chamar essas funções a partir de uma operação que recebe as dependências explicitamente. Extrair `app.shared` apenas quando mais de um módulo precisar da mesma semântica estável.
3. Implementar adaptadores próximos ao módulo. Compartilhar a gestão do pool. Manter transações curtas e não esperar HTTP externo com uma conexão ou lock em uso. Seguir o [procedimento de migração](BANCO.md) se houver persistência aprovada.
4. Projetar o resultado para o BFF sem expor tabelas. Definir por operação os métodos, a autenticação, os corpos aceitos, os limites, o esquema de saída e o tratamento de falhas.
5. Injetar dependências no sistema, criar testes de função pura, contrato, integração e falhas, e registrar a latência após aquecimento. Rodar a [suíte do backend](../api/README.md) e, quando o cliente mudar, o [scheme de integração](XCODE.md).

Veja também as [decisões técnicas](DECISOES-ARQUITETURAIS.md) e a [operação no Railway](RAILWAY.md).
