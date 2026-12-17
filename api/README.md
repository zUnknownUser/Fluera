# API do Fluera

Servidor técnico único. O diretório `api/` é uma unidade de implantação independente. A documentação, o Compose local e o medidor de carga ficam na raiz do monorepo. Para iniciar rapidamente pelo Docker, siga o [guia da raiz](../README.md).

## Contrato

O arquivo [OpenAPI 3.0.3](resources/openapi.json) é a descrição pública. As rotas aceitam GET sem corpo e sem parâmetros de consulta. Não há autenticação ou dados pessoais nesta etapa.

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

Cada resposta do Ring contém `X-Request-Id` e `Cache-Control: no-store`. Uma identificação de entrada com 1 a 64 letras ASCII, números, pontos, traços ou sublinhados é reaproveitada. Na falta de um valor válido o servidor gera um UUID. Use identificadores técnicos sem dados pessoais. As falhas seguem o formato `{"code":"not_ready","requestId":"mac-test-01"}`. Problemas de protocolo podem ser recusados diretamente por Jetty ou por um proxy antes do Ring.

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
clojure -M:migrate
clojure -M:run
```

Esses comandos usam apenas o banco do Compose. Se a API do Compose já estiver rodando, pare-a com `docker compose stop api` na raiz antes de usar a porta 8080. A JVM não importa `.env` automaticamente. Use Ctrl+C para pedir o encerramento. Uma migração com erro retorna código 1. O servidor não executa alterações de schema no boot.

## Testes

- `clojure -M:test` em `api/` roda os testes de configuração, ciclo de vida, HTTP, contrato, logs, pool e percentis. Não exige um banco ativo.
- `docker compose --profile test run --rm --build integration` na raiz inicia o banco isolado em rede interna. Esse é o caminho recomendado para testar a integração no Mac.
- `clojure -M:integration` em `api/` funciona com um PostgreSQL de teste acessível a partir do host e `TEST_DATABASE_URL` explicitamente definida. O banco deve terminar em `_test`. O contêiner `db-test` não publica portas no host. Nunca aponte o alias para uma instalação em produção.
- `python3 -B -m unittest discover -s scripts -p test_load.py -v` na raiz testa o medidor local. Os [comandos de carga](../docs/RAILWAY.md) exigem a API em execução.

## Configuração HTTP e observabilidade

| Variável | Padrão | Significado |
| --- | ---: | --- |
| `API_HOST` | `0.0.0.0` | Interface de escuta. Para execução direta local, use `127.0.0.1` |
| `PORT` | 8080 | Porta de 1 a 65535, injetada pelo Railway |
| `HTTP_IDLE_TIMEOUT_MS` | 10000 | Inatividade da conexão, 500 a 120000 ms |
| `HTTP_STOP_TIMEOUT_MS` | 8000 | Espera para drenar o servidor, 100 a 120000 ms |
| `HTTP_MAX_BODY_BYTES` | 16384 | Limite de 1 a 1048576 bytes, os GET atuais exigem corpo vazio |
| `HTTP_MAX_THREADS` | 32 | Máximo de threads Jetty, 12 a 256 |
| `SLOW_DB_MS` | 200 | Limiar de alerta da consulta, 1 a 60000 ms |
| `METRICS_WINDOW` | 1024 | Últimas 1 a 16384 amostras por rota |
| `METRICS_LOG_EVERY` | 100 | A cada 1 a 100000 requisições por rota, emitir percentis |

A configuração do banco e os limites de conexão, socket, aquisição e consulta estão no [guia do PostgreSQL](../docs/BANCO.md). A [arquitetura](../docs/ARQUITETURA-BACKEND.md) detalha os tempos registrados. O [guia de operação](../docs/RAILWAY.md) inclui pré-deploy, rede privada e os limites do formato legado do Railway.
