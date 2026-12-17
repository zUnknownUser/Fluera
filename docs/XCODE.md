# Fluera no Mac · Fundação iOS

Abra [ios/Fluera.xcodeproj](../ios/Fluera.xcodeproj) com o Xcode 16 ou mais recente, Swift 6 e um simulador de iPhone com iOS 17 ou posterior. O pacote local também admite macOS 14+ para rodar seus testes fora do simulador. O projeto foi escrito diretamente no formato do Xcode. Não há gerador, dependência externa do Swift ou etapa de instalação de Pods.

**Comportamento esperado** — ao rodar o app, a janela estará vazia. O alvo hospeda a composição de dependências em SwiftUI com `EmptyView`. Não há telas, conteúdo, contas, widget ou atividade de rede no lançamento. A verificação das três rotas reais acontece apenas com a suíte de integração.

## Arquitetura

| Parte | Responsabilidade |
| --- | --- |
| [Fluera](../ios/Fluera) | Ponto de entrada, leitura de configuração do bundle e composição. `AppServices` fornece a porta opcional para diagnósticos. Origem vazia desabilita o cliente. Origem inválida gera erro de configuração e o app segue sem cliente. |
| [LearningCore](../ios/Learning/Sources/LearningCore) | Contrato `SystemProbing` e resultados imutáveis em Swift puro, sem dependência de interface ou rede. |
| [LearningData](../ios/Learning/Sources/LearningData) | Implementa a porta. Converte JSON e cabeçalhos em `SystemReport`, valida a origem e controla o transporte no ator `APIClient`. Depende apenas de LearningCore e SDKs do sistema. |
| [FlueraTests](../ios/FlueraTests) | Testes de configuração no host iOS e integração optativa com a API real. |
| [LearningDataTests](../ios/Learning/Tests/LearningDataTests) | Testes de contrato e transporte com respostas e esperas injetadas, sem servidor. |

Mantenha o sentido das dependências `Fluera → LearningData → LearningCore`. O app também conhece as interfaces de LearningCore. Novos adaptadores devem converter objetos externos na borda e receber dependências por inicializador. Não adicione um target antes de identificar um limite concreto.

### Rede

Apenas as sondas técnicas estão acessíveis pela porta. O adaptador valida o cabeçalho `X-Request-Id` e mapeia os seguintes resultados.

| GET | Resposta esperada | Resultado |
| --- | --- | --- |
| `/health` | 200 com `status=ok` | `.healthy` |
| `/ready` | 200 com `status=ready` | `.ready` |
| `/ready` | 503 com `code=not_ready` e `requestId` igual ao cabeçalho | `.notReady` imediatamente |
| `/v1/system/info` | 200 com `apiVersion=v1` | `.information(apiVersion: "v1")` |

A sessão efêmera nasce na primeira requisição, sem cache HTTP, cookies, credenciais salvas ou redirecionamentos. O limite da resposta é de 512 KiB, com timeout de 8 s por solicitação e 15 s por recurso. Um GET pode repetir até três vezes em falhas transitórias, com atraso exponencial, variação aleatória e respeito a `Retry-After`. Se o servidor pedir espera maior que 60 s, o cliente encerra a tentativa e preserva a restrição durante o prazo. Cancelamentos interrompem a operação. O sinal `HTTP` no Instruments usa o subsistema `br.com.fluera.app` e a categoria `LearningData`, sem registrar corpos ou credenciais.

## Primeira execução

Use um terminal na raiz do repositório. No Xcode, confirme a seleção do pacote de ferramentas em **Settings → Locations → Command Line Tools** e instale um runtime de iPhone se necessário.

```bash
open ios/Fluera.xcodeproj
xcodebuild -version
xcodebuild -list -project ios/Fluera.xcodeproj
xcrun simctl list devices available
```

Escolha **Fluera** e um iPhone no simulador. Use **⌘R** para abrir o host ou **⌘U** para testar a montagem de dependências. Não é necessário cadastrar um time para o simulador. O scheme **FlueraIntegration** serve somente para testes e exige API e banco disponíveis.

Para reproduzir pelo terminal, selecione automaticamente um iPhone instalado a partir do iOS 17. Se houver vários, prefira o já iniciado. Também é possível definir `SIM_ID` manualmente com o UUID listado acima.

```bash
SIM_ID=$(xcrun simctl list devices available --json | python3 -c '
import json, re, sys
phones = []
for runtime, devices in json.load(sys.stdin)["devices"].items():
    version = re.search(r"iOS-([0-9]+)", runtime)
    if version and int(version[1]) >= 17:
        phones.extend(d for d in devices if "iPhone" in d.get("deviceTypeIdentifier", d["name"]))
if not phones:
    sys.exit("Instale um simulador de iPhone com iOS 17 ou superior.")
print(max(phones, key=lambda d: d["state"] == "Booted")["udid"])')
DEST="platform=iOS Simulator,id=${SIM_ID:?Falta o UUID do simulador}"
xcodebuild -project ios/Fluera.xcodeproj -scheme Fluera -configuration Debug -destination "$DEST" build
xcodebuild -project ios/Fluera.xcodeproj -scheme Fluera -destination "$DEST" test
```

O pacote tem suíte própria. Execute as duas configurações para conferir o limite entre HTTP local de desenvolvimento e HTTPS obrigatório em Release.

```bash
(cd ios/Learning && swift test && swift test -c release)
```

## Integração optativa no simulador

Inicie a API e o PostgreSQL seguindo o [guia do backend](../api/README.md). No mesmo terminal em que definiu `DEST`, confirme a prontidão e rode o segundo scheme.

```bash
curl -fsS http://localhost:8080/ready
xcodebuild -project ios/Fluera.xcodeproj -scheme FlueraIntegration -destination "$DEST" test
```

Confira se `ServiceIntegrationTests.testRunningAPIAndDatabase` passou e não ficou ignorado. Esse teste usa a URL do bundle, exige três IDs de requisição distintos e falha quando o PostgreSQL está indisponível. A flag `FLUERA_RUN_INTEGRATION=1` só é aplicada pela ação Test do segundo scheme. O scheme padrão exclui a classe de integração.

## Configuração local e aparelho

- [Base.xcconfig](../ios/Config/Base.xcconfig) herda opcionalmente `ios/Config/Local.xcconfig`, ignorado pelo Git. O bundle ID provisório é `br.com.fluera.app`. Os arquivos [Debug.plist](../ios/Config/Debug.plist) e [Release.plist](../ios/Config/Release.plist) complementam o Info.plist gerado pelo Xcode.
- Em Debug, a origem padrão é `http://localhost:8080`. Só há exceção de rede local no plist de Debug e o cliente só admite HTTP em loopback. Em Release a origem está vazia e o cliente exige HTTPS quando configurado. Defina apenas esquema, host e porta opcional. A versão faz parte da rota.
- Em iPhone físico, `localhost` aponta para o telefone. Para acessar uma API disponível nesse aparelho, informe o endereço HTTPS com certificado confiável. Mantenha o banco privado. Para testar apenas a composição, o host abre mesmo sem API.
- Para assinar em aparelho, defina seu time e um identificador exclusivo em `Local.xcconfig`, com assinatura automática. Não há App Groups ativos. O arquivo `Shared.entitlements` preexistente fica fora dos targets.

Modelo opcional para `ios/Config/Local.xcconfig`. Substitua apenas os campos necessários. Use a variável de barra para evitar que o Xcode interprete `//` como comentário. Nenhum segredo deve entrar no bundle.

```xcconfig
DEVELOPMENT_TEAM = SEU_TIME
FLUERA_ID = br.com.seudominio.fluera
FLUERA_DEBUG_API = https:$(FLUERA_SLASH)$(FLUERA_SLASH)seu-host.example
```

## Verificação estrutural

```bash
plutil -lint ios/Fluera.xcodeproj/project.pbxproj ios/Config/Debug.plist ios/Config/Release.plist ios/Config/Shared.entitlements
python3 scripts/check_xcode.py
```

Estas verificações foram executadas no Windows. Conferem a leitura dos arquivos, referências, associação dos produtos locais, configurações e schemes. A compilação Swift, a resolução pelo Xcode, os testes no macOS e no iOS, a assinatura e a integração com o serviço real continuam pendentes de execução no Mac.
