# PostgreSQL e migrações

O banco da Etapa 02 contém uma única tabela técnica, `schema_migrations`. Os dois scripts anteriores seguem intactos em [api/deferred](../api/deferred), fora do classpath e da imagem. Nenhuma estrutura de produto entra no fluxo de migração.

## Execução no Mac

Com o Docker Desktop em execução, parta da raiz do repositório. Se já existir um `.env`, preserve a senha do volume local. O comando abaixo cria o arquivo somente no primeiro uso.

```sh
test -f .env || (umask 077 && printf 'POSTGRES_PASSWORD=%s\n' "$(openssl rand -hex 24)" > .env)
docker compose up -d --build --wait
docker compose logs migrate
docker compose run --rm migrate
curl -i http://127.0.0.1:8080/ready
docker compose exec db psql -U tutor -d tutor -c 'SELECT version, migration_name, applied_at FROM schema_migrations ORDER BY version'
```

O Compose aguarda o banco, executa `migrate` e só inicia a API após sucesso. Em um banco vazio, o evento `db.migration` deve indicar `version=1` e `applied=1`. Repetir o comando sem alterações deve produzir `applied=0`. Um erro encerra o processo de migração com código 1.

Para usar Clojure CLI instalado no Mac com o PostgreSQL local do Compose, rode da raiz. A leitura de `.env` abaixo assume a senha hexadecimal gerada acima.

```sh
docker compose up -d --wait db
export DB_URL=jdbc:postgresql://127.0.0.1:5432/tutor DB_USER=tutor
export POSTGRES_PASSWORD="$(sed -n 's/^POSTGRES_PASSWORD=//p' .env)"
unset DATABASE_URL
cd api
clojure -M:migrate
```

## Ambiente e limites

[pool/settings](../api/src/app/infrastructure/database/pool.clj) recebe o mapa de ambiente explicitamente.

- Com `DATABASE_URL` preenchida, ela prevalece sobre as demais credenciais. Use a referência à URL privada do PostgreSQL no Railway, no formato `postgresql://usuario:senha@host:5432/banco`. O prefixo `postgres://` também é aceito. Caracteres reservados nas credenciais devem ser codificados conforme a [documentação do driver PostgreSQL](https://jdbc.postgresql.org/documentation/use/).
- Sem `DATABASE_URL`, informe `DB_URL` no formato `jdbc:postgresql://host:5432/banco`, `DB_USER` e `POSTGRES_PASSWORD`.
- O nome do banco aceita letras ASCII, dígitos, hífen e sublinhado, com até 63 caracteres. A porta padrão é 5432. O único parâmetro aceito na URL é `sslmode`. O padrão `prefer` admite conexão sem TLS. Para exigir verificação de certificado e hostname, configure `?sslmode=verify-full` e a CA correspondente ao servidor. Não use URLs públicas de produção para testes locais.
- A senha é entregue ao HikariCP separada da URL JDBC. Não registre as variáveis do ambiente nem a configuração completa.

| Variável | Padrão | Faixa e efeito |
| --- | ---: | --- |
| `DB_POOL_MAX` | 5 | De 1 a 128 conexões por instância da API |
| `DB_POOL_MIN` | 0 | De 0 até o máximo, para conexões ociosas |
| `DB_ACQUIRE_TIMEOUT_MS` | 1500 | De 500 a 60000 ms de espera por conexão livre |
| `DB_CONNECT_TIMEOUT_SECONDS` | 3 | De 1 a 60 s para abrir conexão de rede |
| `DB_QUERY_TIMEOUT_SECONDS` | 2 | De 1 a 120 s por comando PostgreSQL, inclusive migrações |
| `DB_SOCKET_TIMEOUT_SECONDS` | 10 | Maior que o limite de consulta e até 180 s para leitura do socket |

A API abre o pool sem bloquear a inicialização por falha de conexão. `GET /ready` solicita uma conexão e executa `SELECT 1`. Uma falha de SQL ou aquisição marca o serviço como indisponível. O tempo de espera do pool e a duração da consulta são medidos separadamente. O limite de consulta atua no servidor e uma falha de rede ainda pode estender a espera até o timeout de leitura. A prontidão confirma conectividade, sem verificar a estrutura do schema.

Os contadores de conexões ativas, ociosas, totais, limite e filas vêm do HikariCP. São amostras instantâneas. Antes de aumentar o máximo, compare o tempo de fila com o tempo SQL e com a capacidade do banco. Reserve espaço para todas as instâncias simultâneas, inclusive durante substituições, uma conexão do migrador e conexões administrativas.

## Fluxo da migração

1. [migrations.clj](../api/src/app/infrastructure/database/migrations.clj) carrega somente os nomes da lista `manifest`. Lê os arquivos em UTF-8, normaliza quebras de linha para LF e calcula SHA-256 antes de solicitar uma conexão.
2. Uma transação `READ COMMITTED` adquire um lock consultivo do PostgreSQL. Execuções concorrentes esperam a liberação até o limite configurado. A segunda execução lê o histórico já confirmado pela primeira.
3. O histórico gravado deve corresponder a um prefixo exato do manifesto, incluindo versão, nome e hash. Uma divergência bloqueia a migração. Não edite um arquivo já aplicado, nem o hash registrado.
4. O DDL e a inserção do histórico ficam na mesma transação. Qualquer erro reverte todo o lote e libera o lock. O processo encerra o pool com `with-open`.

Para incluir uma migração futura aprovada, crie o próximo arquivo `NNN_nome.sql` em [resources/migrations](../api/resources/migrations), com uma instrução SQL transacional por arquivo, e adicione o nome no fim do manifesto. Atualize os testes de versão e tabelas. Execute a suíte com banco vazio, repita sobre o histórico atual e avalie a duração do lock antes do pre-deploy. DDL que exige execução fora de transação precisa de um plano separado. Uma migração já confirmada exige correção por nova versão ou restauração planejada.

## Testes isolados

Rode da raiz do repositório.

```sh
docker compose --profile test run --rm --build unit
docker compose --profile test run --rm --build integration
docker compose --profile test stop db-test
```

A integração utiliza `db-test` em rede separada e dados em memória. Quem usar `clojure -M:integration` em `api/` precisa definir `TEST_DATABASE_URL` apontando explicitamente para um PostgreSQL de teste. O nome do banco deve terminar em `_test`. Cada caso de banco cria um schema com UUID e remove somente esse schema no encerramento. A credencial de teste precisa ter permissão para criá-lo.

Os testes cobrem a conexão, o fechamento do pool, a primeira migração, reexecução, alteração de checksum, concorrência de migradores e rollback de DDL. A falha intencional em [test/migrations](../api/test/migrations) está restrita ao classpath de teste.
