# Operação da API no Mac e no Railway

## Estado do serviço

A API e o PostgreSQL estão ativos no Railway. O backend com CRUD de conta e a migração 002 foram publicados em `master` no commit `b046e26`. O resultado da CI de `582df3d` é histórico. Consulte [Continuação](CONTINUACAO.md) para o estado das validações.

| Evidência | Resultado | O que confirma |
| --- | --- | --- |
| `db.migration` no deploy `7761f635` | `version=2`, `applied=1` | Aplicação da migração 002 no banco do Railway |
| `db.migration` no deploy `410f79bb` | `version=2`, `applied=0` | Reexecução na mesma versão, sem novas migrações |
| `GET /ready` | HTTP 200 | Prontidão da API e acesso ao banco naquele momento |
| `GET /v1/account` sem token | HTTP 401 | Recusa de uma requisição sem autenticação |
| `POST /v1/conversation/turn` com JSON válido e sem token em 17/12/2026 | HTTP 401 | A rota publicada exige autenticação. A resposta do provedor não foi exercitada |

O commit `548ab9f` introduziu a conversa por texto. A [rota de voz](../api/README.md#voz-de-maya) usa o mesmo serviço e tem configuração independente. Para verificar um deploy, envie o exemplo de cada rota sem token e espere 401. Para confirmar a síntese, use uma conta de teste autorizada e confira o WAV de uma frase inédita. A abertura do app usa uma gravação local. Consulte [Continuação](CONTINUACAO.md#conversação) para os resultados. O CRUD de conta de ponta a ponta segue sem validação. Não é preciso reaplicar a 002 ou recriar os serviços para verificar o login.

Quando o turno retorna 200 e a voz retorna 503, procure `voice.unavailable` pelo identificador da requisição. A categoria `payment_required` corresponde a HTTP 402 da ElevenLabs. Confira o acesso da conta à biblioteca e os créditos do provedor. Outras categorias distinguem falta de configuração, autenticação do provedor, acesso, voz ausente, limites e áudio inválido. Não registre cabeçalhos, transcrições ou o corpo de erro externo.

## Imagem da API

O `api/Dockerfile` atende ao desenvolvimento local, ao migrador e ao servidor. O contexto de build é `api/`. A imagem exclui o iOS, os rascunhos SQL de `api/deferred/` e as credenciais locais.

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

Se já houver `.env`, preserve os valores pessoais e confira as opções locais em `.env.example`. Use uma senha hexadecimal aleatória, pois ela também fará parte da URI de teste. Alterar a variável de um banco já inicializado não troca a senha que está no volume. Nunca publique `.env` nem compartilhe a saída de `docker compose config` sem `--quiet`, que inclui variáveis expandidas.

O Compose mantém a porta 5432 do banco de desenvolvimento e a 8080 da API no loopback. O contêiner `migrate` aguarda o PostgreSQL, aplica as migrações pendentes do [manifesto](BANCO.md) e sai com código zero em caso de sucesso. A API aguarda esse término e o Compose verifica `/ready`. Para repetir a migração usando a imagem atual e testar as duas suítes, siga esta sequência.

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
for rota in /health /ready /v1/system/info; do
  python3 scripts/load.py --path "$rota" --warmup 100 --requests 500 --concurrency 4 || break
done
```

O primeiro comando valida o medidor `scripts/load.py` contra um servidor descartável. O segundo mede somente as três sondas da API local. As latências obtidas não representam as operações de conta nem o desempenho do Railway. O cliente usa conexões HTTP/1.1 reutilizáveis, com até quatro requisições simultâneas e sem retentativas. Faz uma nova requisição assim que a anterior termina. O argumento `--port` permite escolher outra porta de loopback.

- A seção `sample` do JSON exclui o aquecimento `warmup`. A duração individual vai do início do envio à leitura do corpo. Inclui o transporte e exclui a validação JSON feita pelo cliente.
- Os percentis em milissegundos usam a posição superior de cada fração da série ordenada de sucessos. Falhas de transporte, status diferente de 200, ausência de `X-Request-Id` e corpo inválido contam como erros. Um erro em qualquer fase produz código de saída 1. Sem sucessos, os percentis ficam nulos.
- Registre o JSON por rota, modelo do Mac, revisão do código, limites de CPU e memória do Docker, versão da JVM, volume de dados e atividade concorrente. Repita o cenário com as mesmas condições. Compare com as janelas `http.latency` do servidor e as métricas do pool. Essas janelas podem incluir probes e aquecimento. Percentis de amostras diferentes não devem ser subtraídos entre si.

## Imagem e recursos

O estágio `dependencies` usa a [imagem oficial do Clojure CLI](https://github.com/docker-library/official-images/blob/master/library/clojure) com Java 21. Separar a resolução de `deps.edn` permite reutilizar o cache quando mudam apenas os fontes. O estágio `tests` contém também `test/`. O estágio final `runtime` reúne o JRE, os JARs resolvidos, os fontes e os recursos. Usa a [imagem Temurin em Ubuntu Noble](https://github.com/adoptium/containers/blob/main/21/jre/ubuntu/noble/Dockerfile), que inclui o `curl` usado pelo healthcheck local.

A JVM executa em primeiro plano com UID 10001. A imagem deixa até 60% da memória detectada pelo Java para o heap e reserva espaço para metaspace, buffers, pilhas e compilação JIT. O limite local de 768 MiB é uma configuração inicial, sujeita a medição. Verifique uso real e pausas sob carga antes de ajustar. O tempo de parada do contêiner é de 20 s, acima de `HTTP_STOP_TIMEOUT_MS=8000`. Ao elevar esse timeout, ajuste também a janela de encerramento.

## Conferência do ambiente existente

Use o serviço já provisionado. O histórico registra deploy automático a partir de `master` com **Wait for CI**. Confira se essa configuração continua ativa antes de enviar alterações à branch, pois um push pode iniciar outra implantação. Ao investigar uma implantação, identifique o ambiente, o ID do deploy e a revisão associada. Examine o resultado da CI daquela revisão e os eventos do migrador e da API.

- Para o monorepo, a [raiz de referência](https://docs.railway.com/deployments/monorepo) é `/api`, com o Dockerfile dessa pasta. Confira as configurações efetivas do serviço no painel.
- Use a [referência privada do PostgreSQL](https://docs.railway.com/databases/postgresql) em `DATABASE_URL`. Mantenha o banco na [rede privada](https://docs.railway.com/networking/private-networking) e as variáveis de teste restritas ao ambiente isolado. Não copie valores de conexão para logs ou documentação.
- Para verificar contas, confira o ambiente e o projeto Firebase com o responsável pelo serviço. Veja os [requisitos da API](../api/README.md#conta-autenticada). Não registre tokens nem credenciais do servidor.

### Parâmetros de referência

A tabela preserva os parâmetros de implantação da fundação para comparação. Os valores ativos devem ser conferidos no ambiente selecionado. Alterações no serviço ou uma nova publicação dependem do escopo autorizado.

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

### Diagnóstico e recuperação

Compare `db.migration`, a inicialização da API e o healthcheck no mesmo deploy. Para verificar as duas respostas HTTP sem exibir dados da conta, defina `API_ORIGIN` com a origem HTTPS da API, sem barra final, e execute sem credenciais.

```sh
curl -q -sS -o /dev/null -w 'ready HTTP %{http_code}\n' "${API_ORIGIN:?Defina a origem HTTPS da API}/ready"
curl -q -sS -o /dev/null -w 'account sem token HTTP %{http_code}\n' "${API_ORIGIN:?Defina a origem HTTPS da API}/v1/account"
```

Se a implantação falhar, confira primeiro a migração, a conexão privada e a disponibilidade do banco. Reverter a imagem da API não desfaz o SQL confirmado. Para uma correção posterior ou uma restauração planejada, consulte o [guia do banco](BANCO.md).
