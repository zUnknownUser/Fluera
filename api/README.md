# API do Fluera

A API reúne as sondas técnicas, o CRUD de conta e a conversação. O diretório `api/` é a unidade de implantação. O Compose e o medidor de carga ficam na raiz do monorepo. Para iniciar pelo Docker, siga o [guia da raiz](../README.md).

## Conta autenticada

O commit `b046e26` de `master` inclui o CRUD de `/v1/account` e a [migração 002, já aplicada no Railway](../docs/BANCO.md#versão-2-confirmada-no-railway). Consulte o contrato OpenAPI em `api/resources/openapi.json` para os corpos de cada operação, códigos de resposta e exemplos.

| Método em `/v1/account` | Operação sobre o perfil do UID autenticado |
| --- | --- |
| GET | Consultar o perfil |
| POST | Criar o perfil |
| PUT | Atualizar o perfil |
| DELETE | Remover apenas o perfil no PostgreSQL. A identidade Firebase permanece separada |

O servidor identifica o usuário pelo UID do token Firebase verificado. O Firebase Admin admite credenciais padrão do ambiente (ADC) ou a conta de serviço em `FIREBASE_SERVICE_ACCOUNT_JSON`, com `FIREBASE_PROJECT_ID`. Confira qual opção está configurada no ambiente de teste e se o cliente usa o mesmo projeto. Mantenha as credenciais do servidor fora do cliente, dos arquivos versionados e dos logs.

No Railway, `GET /v1/account` sem token retornou HTTP 401. A validação com identidade real está pendente. A [continuação](../docs/CONTINUACAO.md) separa os resultados com verificador simulado dos testes necessários com os provedores.

## Conversação

`POST /v1/conversation/turn` usa o mesmo token Firebase da conta. Não exige um perfil no PostgreSQL. O [contrato OpenAPI](resources/openapi.json) inclui exemplos de entrada e saída para o cenário `missed-flight`, de Heathrow a Edimburgo.

- Envie JSON com a variante `standard` ou `challenge` e de 1 a 10 turnos da tentativa atual, em ordem. Cada turno inclui a fala de Maya (`maya`, até 300 caracteres), a resposta do aluno (`learner`, até 500) e o nível de ajuda (`help`, de 0 a 3). O limite padrão do corpo inteiro é 16 KiB.
- A resposta inclui a próxima fala, pista, início de frase, exemplo, habilidades e avaliação de um trecho. `feedback.index` conta a partir de zero em `turns`. Para treinar esse momento, mantenha os turnos anteriores e envie a mesma pergunta com a nova resposta.
- `completed` só é verdadeiro quando o aluno comunicou a perda do voo, informou a necessidade de chegar antes das 18h e confirmou uma opção a tempo. Perguntar o portão é opcional.

### Voz de Maya

`POST /v1/conversation/voice` exige o mesmo token Firebase e recebe apenas a fala a sintetizar em inglês, por exemplo `{"text":"How can I help you today?"}`. O texto deve conter de 1 a 300 pontos de código Unicode, sem NUL e com pelo menos um caractere além de espaços em branco. O app deve avisar que a voz é gerada por IA.

A resposta de sucesso usa `audio/wav` com `Cache-Control: no-store` e até 1.572.864 bytes incluindo o cabeçalho RIFF de 44 bytes. O PCM é mono, 24 kHz e 16 bits little-endian. Falhas retornam o JSON de erro habitual. A indisponibilidade da voz não altera o turno.

O servidor usa a [síntese de voz da ElevenLabs](https://elevenlabs.io/docs/api-reference/text-to-speech/convert) com **Lucy – Natural Conversation**, ID `k3aBLZ4CYlclaAsNbEhg`. A voz está fixa no adaptador. O modelo é `eleven_flash_v2_5`, com idioma inglês e saída `pcm_24000`. A [configuração de voz](https://elevenlabs.io/docs/api-reference/voices/settings/get) usa velocidade de 0,96, estabilidade de 0,48, similaridade de 0,8 e reforço de voz ativo. A conversão fornece áudio sem transcrição de conferência. Para avaliar a pronúncia e a fluidez, é necessário ouvir uma resposta real.

### Configuração e limites

Configure as credenciais **somente no ambiente do servidor**. O Compose as repassa apenas ao serviço `api`. Não registre valores ou tokens.

- **Conversação e avaliação.** A API seleciona o primeiro valor não vazio de `OPENAI_API_KEY`, `OPEN_AI_KEY` ou `open_ai_key`. A opção `OPENAI_MODEL` substitui o padrão [gpt-5.4-mini](https://developers.openai.com/api/docs/models/gpt-5.4-mini) por um modelo compatível com [saída estruturada](https://developers.openai.com/api/docs/guides/structured-outputs).
- **Voz.** A API usa `ELEVENLABS_API_KEY` de uma conta com acesso à voz Lucy e à síntese de fala. Sem essa configuração, a rota de voz autenticada devolve 503. A conversa pela OpenAI continua independente. A Lucy é uma voz da biblioteca. O [plano da ElevenAPI](https://elevenlabs.io/pricing/api) da conta da chave deve permitir o uso da Voice Library pela API. A reprodução das gravações do app independe dessa permissão.

O servidor envia as falas em texto e os níveis de ajuda à OpenAI com `store: false`. A ElevenLabs recebe apenas o texto a ler e os parâmetros de síntese. Nenhum dos dois recebe UID, token Firebase ou gravações do aluno. O backend do Fluera não persiste a transcrição nem o áudio. Aplicam-se as regras de retenção de cada provedor. O histórico fornecido pelo cliente orienta a prática e não constitui um registro verificado de desempenho.

| HTTP | Resultado |
| --- | --- |
| 400 ou 413 | Entrada inválida ou corpo acima do limite |
| 401 | Token ausente, inválido ou revogado |
| 429 | Limite local de tentativas ou simultaneidade atingido |
| 503 | Falha na verificação de identidade, credencial de IA ausente, provedor indisponível, recusa, prazo excedido ou resposta inválida |

Cada rota tem cotas independentes. Cada processo aceita por rota até 12 tentativas por UID por minuto, 60 no total por minuto e 500 por dia. As janelas são fixas em UTC. O máximo simultâneo por rota é de uma por UID e quatro por processo. Tentativas enviadas ao provedor contam mesmo se falharem. Uma reinicialização zera os contadores e cada réplica tem sua própria cota. Esses limites não garantem um teto financeiro global. Cada chamada ao provedor tem prazo de 7 segundos, sem repetição automática pela aplicação. A saída do turno fica limitada a 600 tokens. A voz segue o limite de bytes acima.

## Diagnóstico

As três rotas a seguir aceitam GET sem corpo e sem parâmetros de consulta. Essas restrições são específicas do diagnóstico.

| Chamada | HTTP 200 | Comportamento |
| --- | --- | --- |
| `GET /health` | `{"status":"ok"}` | Verificação do processo, sem acesso ao banco |
| `GET /ready` | `{"status":"ready"}` | Obtém conexão do pool e executa `SELECT 1` |
| `GET /v1/system/info` | `{"apiVersion":"v1"}` | Versão pública do contrato para o cliente |

```sh
curl -i http://localhost:8080/health
curl -i -H 'X-Request-Id: mac-test-01' http://localhost:8080/ready
curl -i http://localhost:8080/v1/system/info
```

As respostas técnicas do Ring incluem `X-Request-Id` e `Cache-Control: no-store`. Uma identificação de entrada com 1 a 64 letras ASCII, números, pontos, traços ou sublinhados é reaproveitada. Na falta de um valor válido o servidor gera um UUID. Use identificadores técnicos sem dados pessoais. As falhas seguem o formato `{"code":"not_ready","requestId":"mac-test-01"}`. Problemas de protocolo podem ser recusados diretamente por Jetty ou por um proxy antes do Ring.

### Erros das rotas de diagnóstico

| HTTP | Código | Condição |
| ---: | --- | --- |
| 400 | `invalid_request` | Corpo não vazio dentro do limite, tamanho inválido ou query não vazia |
| 404 | `not_found` | Caminho desconhecido |
| 405 | `method_not_allowed` | Método incompatível em caminho conhecido. Inclui `Allow: GET` |
| 413 | `payload_too_large` | Tamanho declarado ou observado acima do limite |
| 500 | `internal_error` | Falha inesperada ou violação do contrato de saída |
| 503 | `not_ready` | Falha de conexão ou consulta na verificação de prontidão |

## Clojure CLI no macOS

A imagem usa Java 21. A execução pelo código-fonte foi exercitada com Java 17. Para desenvolvimento sem imagem da API, use JDK 17 ou 21 e Clojure CLI com `deps.edn`. Na primeira execução a CLI precisa acessar Maven Central e Clojars.

```sh
# Da raiz do repositório
java -version
clojure -Sdescribe
(cd api && clojure -M:test)
test -f .env || (umask 077 && printf 'POSTGRES_PASSWORD=%s\n' "$(openssl rand -hex 24)" > .env)
docker compose up -d --wait db
unset DATABASE_URL
export DB_URL=jdbc:postgresql://127.0.0.1:5432/tutor
export DB_USER=tutor
export POSTGRES_PASSWORD="$(sed -n 's/^POSTGRES_PASSWORD=//p' .env)"
export API_HOST=127.0.0.1 PORT=8080
cd api
clojure -M:migrate && clojure -M:run
```

Esses comandos preparam a conexão ao banco local do Compose. A autenticação com Firebase requer configuração separada no ambiente da JVM. Se a API do Compose já estiver rodando, pare-a com `docker compose stop api` na raiz antes de usar a porta 8080. A JVM não importa `.env` automaticamente. Use Ctrl+C para pedir o encerramento. Uma migração com erro retorna código 1. O servidor não executa alterações de schema no boot.

## Testes

- `clojure -M:test` em `api/` roda os testes de configuração, ciclo de vida, HTTP, contrato, conversação, cotas, logs, pool e percentis. Não exige banco ativo ou credencial de IA.
- `docker compose --profile test run --rm --build integration` na raiz inicia o banco isolado em rede interna. A suíte também testa a conversação e a entrega binária de voz via Jetty. A autenticação, a OpenAI e a ElevenLabs são simuladas. Para validar a integração real em ambiente autorizado, use uma conta de teste e os exemplos do OpenAPI. Confira o diálogo, o índice do trecho e as habilidades. Ouça uma fala com horários e confira se o áudio corresponde à legenda. A cada envio podem ser consumidos créditos.
- `clojure -M:integration` em `api/` funciona com um PostgreSQL de teste acessível a partir do host e `TEST_DATABASE_URL` explicitamente definida. O banco deve terminar em `_test`. O contêiner `db-test` não publica portas no host. Nunca aponte o alias para uma instalação em produção.
- `python3 -B -m unittest discover -s scripts -p test_load.py -v` na raiz testa o medidor local. Os [comandos de carga](../docs/RAILWAY.md) exigem a API em execução.

## Configuração HTTP e observabilidade

| Variável | Padrão | Significado |
| --- | ---: | --- |
| `API_HOST` | `0.0.0.0` | Interface de escuta. Para execução direta local, use `127.0.0.1` |
| `PORT` | 8080 | Porta de 1 a 65535, injetada pelo Railway |
| `HTTP_IDLE_TIMEOUT_MS` | 10000 | Inatividade da conexão, 500 a 120000 ms |
| `HTTP_STOP_TIMEOUT_MS` | 8000 | Espera para drenar o servidor, 100 a 120000 ms |
| `HTTP_MAX_BODY_BYTES` | 16384 | Limite de 1 a 1048576 bytes. As sondas exigem corpo vazio |
| `HTTP_MAX_THREADS` | 32 | Máximo de threads Jetty, 12 a 256 |
| `SLOW_DB_MS` | 200 | Limiar de alerta da consulta, 1 a 60000 ms |
| `METRICS_WINDOW` | 1024 | Últimas 1 a 16384 amostras por rota |
| `METRICS_LOG_EVERY` | 100 | A cada 1 a 100000 requisições por rota, emitir percentis |

A configuração do banco e os limites de conexão, socket, aquisição e consulta estão no [guia do PostgreSQL](../docs/BANCO.md). A [arquitetura](../docs/ARQUITETURA-BACKEND.md) detalha os tempos registrados. O [guia de operação](../docs/RAILWAY.md) detalha a verificação do serviço ativo, o pré-deploy e a rede privada.
