# Fluera

Aplicativo iOS em Swift 6 com API Clojure/JVM e PostgreSQL. O backend de contas e a migração `002_accounts.sql` foram publicados em `master` no commit `b046e26`. O Railway está ativo e a [migração 002 foi aplicada](docs/BANCO.md#versão-2-confirmada-no-railway) no banco. A autenticação real e o CRUD de ponta a ponta ainda não foram validados.

**Comece por [Continuação](docs/CONTINUACAO.md).** Esta revisão inclui a reorganização do iOS e a configuração do cliente para o Railway. Credenciais e arquivos locais permanecem fora do repositório.

## Obter a versão publicada

Em uma máquina nova, execute uma vez. Se já tiver uma cópia com alterações locais, preserve-a antes de atualizar.

```sh
git clone --branch master https://github.com/zUnknownUser/Fluera.git
cd Fluera
```

## Iniciar o backend local

Parta da raiz que contém `compose.yaml`, com Docker Desktop em execução. Use um banco de desenvolvimento. A inicialização executa as migrações pendentes. Preserve o arquivo `.env` e a senha do volume local se já existirem.

```sh
test -f .env || (umask 077 && printf 'POSTGRES_PASSWORD=%s\n' "$(openssl rand -hex 24)" > .env)
docker compose config --quiet
docker compose up -d --build --wait
curl -fsS http://localhost:8080/ready
```

A resposta esperada é `{"status":"ready"}`. Se a subida falhar, consulte `docker compose ps -a` e examine localmente os logs de `migrate` e `api`. Confira a versão do schema pelo [guia do banco](docs/BANCO.md). Para testar o CRUD autenticado, veja os requisitos da [API](api/README.md).

## Testar no Mac

- **iOS** — identifique a cópia e a origem da API no [guia do Xcode](docs/XCODE.md). Iniciar o Compose não muda o destino configurado no app. Execute separadamente os testes do pacote Swift e os do app.
- **Backend** — na raiz, rode as duas suítes abaixo. O perfil de integração usa um banco de testes separado. Encerre o ambiente local quando terminar.

```sh
docker compose --profile test run --rm --build unit
docker compose --profile test run --rm --build integration
docker compose --profile test down
```

## Guias

| Assunto | Referência |
| --- | --- |
| Entregas, evidências e próximas verificações | [Continuação](docs/CONTINUACAO.md) |
| Aplicativo, dependências e simulador | [Xcode](docs/XCODE.md) |
| Contrato HTTP e execução com Clojure CLI | [API e contrato OpenAPI](api/README.md) |
| Camadas e motivos das escolhas | [Arquitetura do backend](docs/ARQUITETURA-BACKEND.md) e [decisões](docs/DECISOES-ARQUITETURAIS.md) |
| Histórico de migrações, testes isolados e recuperação | [PostgreSQL](docs/BANCO.md) |
| Serviço ativo, Docker e medição local | [Railway](docs/RAILWAY.md) |
| Verificações e medições da etapa 02 | [Estado da fundação](docs/ESTADO-DA-FUNDACAO.md) |
