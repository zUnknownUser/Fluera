# Operação da API no Mac e no Railway

O mesmo [Dockerfile](../api/Dockerfile) atende ao desenvolvimento local, ao comando de migração e ao servidor. O contexto de build é apenas `api/`. O iOS, as propostas de SQL em `api/deferred/`, as credenciais locais e os arquivos do repositório fora dessa pasta ficam de fora da imagem. Este roteiro não pressupõe nenhum recurso já provisionado.

## Ensaio local no macOS

Para estes comandos, use Docker Desktop iniciado, Compose v2 recente ou superior, `openssl`, `curl` e Python 3.10+ para o medidor de carga. Execute a partir da raiz do repositório.

```sh
if [ ! -f .env ]; then
  (umask 077 && printf 'POSTGRES_PASSWORD=%s\n' "$(openssl rand -hex 24)" > .env)
fi
docker compose config --quiet
docker compose --profile test config --quiet
docker compose up -d --build --wait
docker compose ps -a
curl -i http://127.0.0.1:8080/health
curl -i http://127.0.0.1:8080/ready
curl -i http://127.0.0.1:8080/v1/system/info
```

Se já houver `.env`, preserve os valores pessoais e confira [as opções locais](../.env.example). Use uma senha hexadecimal aleatória, pois ela também fará parte da URI de teste. Alterar a variável de um banco já inicializado não troca a senha que está no volume. Nunca publique `.env` nem compartilhe a saída de `docker compose config` sem `--quiet`, que inclui variáveis expandidas.

O [Compose](../compose.yaml) mantém a porta 5432 do banco de desenvolvimento e a 8080 da API no loopback. O contêiner `migrate` aguarda o PostgreSQL, aplica o manifesto técnico e sai com código zero em caso de sucesso. A API aguarda esse término e o Compose verifica `/ready`. Para repetir a migração usando a imagem atual e testar as duas suítes, siga esta sequência.

```sh
docker compose run --rm migrate
docker compose --profile test run --rm --build unit
docker compose --profile test run --rm --build integration
docker compose logs --tail=100 migrate api
```

A integração usa o serviço `db-test`, PostgreSQL independente em rede interna, sem porta publicada, com `tutor_test` em memória temporária. Os testes recebem somente a conexão descartável. Ao terminar, `docker compose --profile test down` encerra os serviços e preserva o volume `progress` do banco local. Evite a opção `-v` para preservar os dados.

Para simular indisponibilidade em ambiente local, execute `docker compose stop db` após a inicialização. Espere HTTP 200 de `/health` e 503 de `/ready`. Execute `docker compose start db` e repita a consulta a `/ready` até o HTTP 200. Se a migração falhar durante a primeira subida, examine os logs de `migrate` e `db` e corrija a causa antes de repetir a subida.

## Medir latência no Mac

```sh
python3 -B -m unittest discover -s scripts -p test_load.py -v
for path in /health /ready /v1/system/info; do
  python3 scripts/load.py --path "$path" --warmup 100 --requests 500 --concurrency 4 || break
done
```

O primeiro comando valida o [medidor](../scripts/load.py) contra um servidor descartável. O segundo mede a API da máquina local. O cliente usa conexões HTTP/1.1 reutilizáveis, com até quatro requisições simultâneas e sem retentativas. Faz uma nova requisição assim que a anterior termina. O argumento `--port` permite escolher outra porta de loopback.

- A seção `sample` do JSON exclui o aquecimento `warmup`. A duração individual vai do início do envio à leitura do corpo. Inclui o transporte e exclui a validação JSON feita pelo cliente.
- Os percentis em milissegundos usam a posição superior de cada fração da série ordenada de sucessos. Falhas de transporte, status diferente de 200, ausência de `X-Request-Id` e corpo inválido contam como erros. Um erro em qualquer fase produz código de saída 1. Sem sucessos, os percentis ficam nulos.
- Registre o JSON por rota, modelo do Mac, revisão do código, limites de CPU e memória do Docker, versão da JVM, volume de dados e atividade concorrente. Repita o cenário com as mesmas condições. Compare com as janelas `http.latency` do servidor e as métricas do pool. Essas janelas podem incluir probes e aquecimento. Percentis de amostras diferentes não devem ser subtraídos entre si.

## Imagem e recursos

O estágio `dependencies` usa a [imagem oficial do Clojure CLI](https://github.com/docker-library/official-images/blob/master/library/clojure) com Java 21. Só uma mudança em `deps.edn` ou na imagem base invalida essa etapa. O estágio `tests` contém também `test/`. O estágio final `runtime` reúne o JRE, os JARs resolvidos, os fontes e os recursos. Usa a [imagem Temurin em Ubuntu Noble](https://github.com/adoptium/containers/blob/main/21/jre/ubuntu/noble/Dockerfile), que inclui o `curl` usado pelo healthcheck local.

A JVM executa em primeiro plano com UID 10001. A imagem deixa até 60% da memória detectada pelo Java para o heap e reserva espaço para metaspace, buffers, pilhas e compilação JIT. O limite local de 768 MiB é uma configuração inicial, sujeita a medição. Verifique uso real e pausas sob carga antes de ajustar. O tempo de parada do contêiner é de 20 s, acima de `HTTP_STOP_TIMEOUT_MS=8000`. Ao elevar esse timeout, ajuste também a janela de encerramento.

## Publicação futura no Railway

**Atenção à mudança da plataforma.** A [documentação de infraestrutura como código](https://docs.railway.com/infrastructure-as-code) informa que novos serviços não podem aderir ao formato antigo e que o Railway encerrará a leitura dos arquivos legados em **1º de janeiro de 2027**. O [railway.toml](../api/railway.toml) solicitado registra os parâmetros para compatibilidade. Para um serviço novo, configure o painel conforme a tabela. A alternativa automatizada é o modelo de IaC da plataforma. A aplicação permanece independente de um SDK de provisionamento.

Este procedimento fica para uma etapa autorizada de publicação. Serviços, armazenamento e tráfego podem ter custo. Revise ambiente e orçamento antes de criar recursos.

1. No ambiente de destino, selecione a instância de PostgreSQL e o serviço da API. Para um projeto novo, configure-os no mesmo ambiente e de preferência na mesma região. Preserve os dados do PostgreSQL em volume persistente. Verifique backups e procedimento de restauração.
2. Configure a [raiz do serviço no monorepo](https://docs.railway.com/deployments/monorepo) em `/api`. Se apenas o conteúdo de `api/` for transferido como repositório independente, use `/`. Aponte para o `Dockerfile` dessa raiz. Somente em um serviço legado já habilitado para Config as Code, o caminho do arquivo de configuração é absoluto em relação ao repositório, como `/api/railway.toml`.
3. Configure [a referência de conexão PostgreSQL](https://docs.railway.com/databases/postgresql) na API. Se o serviço de banco se chamar `Postgres`, use `DATABASE_URL=${{Postgres.DATABASE_URL}}`. Ajuste o nome conforme o serviço existente. Confira que o host é privado, no domínio `railway.internal`. Deixe o proxy TCP público desativado e a variável `DATABASE_PUBLIC_URL` fora da API. A [rede privada](https://docs.railway.com/networking/private-networking) separa os ambientes. Restrinja a variável de teste ao ambiente isolado local.
4. Ajuste os campos de implantação abaixo antes de vincular o repositório e a branch de entrega. Confira as alterações pendentes no painel e só então autorize a publicação.

| Campo | Valor |
| --- | --- |
| Builder | Dockerfile, estágio final `runtime` |
| Start Command | Em branco para herdar `CMD` da imagem, equivalente a `java clojure.main -m app.main` |
| Pre-deploy Command | `java clojure.main -m app.migrate` |
| Pre-deploy Timeout | 180 s como limite inicial |
| Healthcheck Path e Timeout | `/ready`, 180 s |
| Restart Policy | On Failure, até 3 tentativas |
| Draining Time | 20 s ou `RAILWAY_DEPLOYMENT_DRAINING_SECONDS=20` |
| Host e porta | `API_HOST=0.0.0.0`, com `PORT` injetada pelo Railway |

O [pré-deploy](https://docs.railway.com/deployments/pre-deploy-command) roda em contêiner separado com acesso à rede privada. Um erro interrompe a publicação. As migrações devem manter compatibilidade com a versão anterior em execução. O [healthcheck](https://docs.railway.com/deployments/healthchecks) valida a troca de versão. Para acompanhamento contínuo, monitore os logs e o estado da API depois da troca. A [janela de encerramento](https://docs.railway.com/deployments/deployment-teardown) dá tempo para o processo tratar `SIGTERM`, concluir requisições e fechar o pool antes de `SIGKILL`.

5. Confira nos logs o resultado de `db.migration`, o início do processo e o retorno saudável do probe. Se houver necessidade de acesso externo, configure HTTPS somente na API. Valide as três rotas com `curl -i` pela URL HTTPS e confira os IDs de requisição.
6. Se a nova versão falhar, investigue primeiro a migração, o host privado e a disponibilidade do banco. Reverter a imagem anterior não desfaz alterações no PostgreSQL. Uma migração confirmada exige correção posterior compatível ou restauração planejada. Consulte [operação do banco](BANCO.md).
