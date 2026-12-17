# Fluera · Fundação técnica

Etapa 02 · Swift 6, iPhone com iOS 17+, Clojure/JVM e PostgreSQL. A API expõe três rotas técnicas. O app abre uma janela vazia e só acessa a API quando um teste pede. Ainda não existem telas ou regras de produto.

**Para retomar no Mac**, clone o repositório uma vez ou extraia o ZIP completo. Trabalhe na raiz que contém `compose.yaml`. O projeto do Xcode depende de `ios/Learning` e `ios/Config` por caminhos relativos.

```sh
git clone --branch master https://github.com/zUnknownUser/Fluera.git
cd Fluera
```

## 1. Abrir no Xcode

Com Xcode 16+ selecionado, um simulador de iPhone iOS 17+ instalado e Python 3.10+, confira a estrutura antes de compilar.

```sh
python3 scripts/check_xcode.py
xcodebuild -list -project ios/Fluera.xcodeproj
open ios/Fluera.xcodeproj
```

Selecione **Fluera** e um iPhone no simulador. Use ⌘R para executar e ⌘U para testar a composição sem rede. Os testes de transporte são uma suíte separada do pacote local. No macOS 14+ execute `(cd ios/Learning && swift test && swift test -c release)`. O [guia do Xcode](docs/XCODE.md) traz os comandos de build que ficaram para o Mac, seleção de simulador, assinatura e teste em aparelho.

## 2. Iniciar o backend local

Com Docker Desktop iniciado, use os comandos abaixo. Se o arquivo `.env` já existir, confira a senha do banco antes de continuar. O comando de inicialização preserva o arquivo existente.

```sh
test -f .env || (umask 077 && printf 'POSTGRES_PASSWORD=%s\n' "$(openssl rand -hex 24)" > .env)
docker compose config --quiet
docker compose up -d --build --wait
curl -fsS http://localhost:8080/ready
```

A resposta esperada é `{"status":"ready"}`. Se o serviço não subir, consulte `docker compose ps -a` e `docker compose logs --tail=100 migrate api`. A única tabela prevista é `schema_migrations`.

## 3. Validar as duas pontas

Com o backend disponível, selecione **FlueraIntegration** e pressione ⌘U. Verifique que `ServiceIntegrationTests.testRunningAPIAndDatabase` passou sem ser ignorado. A chamada a `/ready` inclui uma consulta ao PostgreSQL. Para executar os testes do servidor de forma isolada e depois encerrar o ambiente local, use a sequência abaixo.

```sh
docker compose --profile test run --rm --build unit
docker compose --profile test run --rm --build integration
python3 scripts/load.py --path /ready --warmup 100 --requests 500 --concurrency 4
docker compose --profile test down
```

## Mapa para continuidade

| Para encontrar | Consulte |
| --- | --- |
| O que mudou, resultados, riscos e próximos testes | [Estado da fundação](docs/ESTADO-DA-FUNDACAO.md) |
| Configuração do iPhone e isolamento entre módulos | [Xcode](docs/XCODE.md) |
| Operação local com ou sem CLI do Clojure | [API](api/README.md) |
| Dependências, fluxo HTTP e inclusão de módulos | [Arquitetura do backend](docs/ARQUITETURA-BACKEND.md) |
| Motivos das escolhas e limitações | [Decisões arquiteturais](docs/DECISOES-ARQUITETURAIS.md) |
| Respostas e códigos de erro | [OpenAPI](api/resources/openapi.json) |
| Banco, timeouts, isolamento e migrações | [PostgreSQL](docs/BANCO.md) |
| Docker, medição e publicação futura | [Railway](docs/RAILWAY.md) |

A validação no Windows usou um banco descartável. Não houve build do iOS, criação de imagem Docker ou deploy. A continuação funcional depende das próximas especificações.
