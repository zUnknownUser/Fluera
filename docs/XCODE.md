# Fluera no Mac · iOS e testes

**Antes de abrir o projeto, identifique a revisão.** Esta revisão inclui o iOS reorganizado e configurado para acessar o Railway; arquivos locais e credenciais não são versionados. Consulte [Continuação](CONTINUACAO.md) para o estado e as validações pendentes.

O projeto referencia `ios/Fluera/GoogleService-Info.plist`, que é ignorado pelo Git e deve ser fornecido localmente para a configuração Firebase. A verificação estrutural exige o arquivo: na cópia isolada, ele estava ausente; na cópia original, o script falhou em `fontes do target Fluera`. Essa verificação ainda precisa ser revisada para a organização atual.

Na rodada mais recente, os **9 testes do pacote Swift passaram**. A execução de **`xcodebuild test` foi interrompida**. Ainda falta concluir a suíte do app e validar autenticação real e CRUD de ponta a ponta. Os resultados da [etapa 02](ESTADO-DA-FUNDACAO.md) referem-se a outra revisão.

## Primeira execução

A fundação foi preparada para Swift 6, iPhone com iOS 17 ou posterior e Xcode 16 ou mais recente. Para o pacote no Mac, a referência é macOS 14 ou posterior. Confirme os requisitos das dependências da cópia selecionada. No Xcode, confira **Settings → Locations → Command Line Tools** e os runtimes instalados.

Nos exemplos, defina `PROJETO` com o caminho do projeto `.xcodeproj` da sua cópia e `PACOTE` com o diretório que contém o `Package.swift` de `Learning`. Use caminhos relativos à raiz dessa cópia. Os comandos não pressupõem uma organização de pastas comum às duas versões.

```bash
xcodebuild -version
xcodebuild -list -project "${PROJETO:?Informe o projeto desta cópia}"
xcrun simctl list devices available
open "$PROJETO"
```

Confira os schemes listados antes de usar os nomes abaixo. Na fundação, **Fluera** abria o app com ⌘R e executava os testes de composição com ⌘U. **FlueraIntegration** executava também as sondas técnicas. Os testes de diagnóstico não cobrem o login.

## Pacote Swift e app

Para repetir a suíte do pacote em Debug e Release, execute separadamente das ações do Xcode.

```bash
swift test --package-path "${PACOTE:?Informe o diretório do pacote Learning}"
swift test --package-path "$PACOTE" -c release
```

Para o app, escolha o UUID de um iPhone disponível e defina `SIM_ID`. No mesmo terminal em que definiu `PROJETO`, rode o build e os testes do scheme correspondente.

```bash
DEST="platform=iOS Simulator,id=${SIM_ID:?Informe o UUID do simulador}"
xcodebuild -project "${PROJETO:?Informe o projeto}" -scheme Fluera -configuration Debug -destination "$DEST" build
xcodebuild -project "$PROJETO" -scheme Fluera -destination "$DEST" test
```

Consulte o relatório do Xcode ou o `.xcresult`. Registre o destino, a revisão e quantos testes passaram, falharam ou foram ignorados. Se a execução parar antes do fim, registre a interrupção. Um build ou `build-for-testing` concluído confirma a compilação.

## Destino da API e diagnóstico

A cópia reorganizada aponta para o [Railway](RAILWAY.md). Antes de testar, confira qual origem de API foi incorporada ao app em Debug ou Release. Na fundação, o padrão de Debug era o servidor local e Release podia iniciar com a origem vazia. Iniciar o [backend local](../README.md#iniciar-o-backend-local) não muda a configuração do app.

Se a cópia tiver o scheme de integração da fundação, defina `API_ORIGIN` com a mesma origem do app, sem barra final. Para o Railway use HTTPS. Para o Compose no simulador, use `http://localhost:8080` apenas se o app estiver configurado para esse destino.

```bash
curl -fsS "${API_ORIGIN:?Confira a origem do app}/ready"
xcodebuild -project "${PROJETO:?Informe o projeto}" -scheme FlueraIntegration -destination "${DEST:?Selecione o simulador}" test
```

Na fundação, apenas a ação Test de `FlueraIntegration` definia `FLUERA_RUN_INTEGRATION=1`. Confira se `ServiceIntegrationTests.testRunningAPIAndDatabase` foi executado e aprovado. Esse teste exige três IDs de requisição distintos e a disponibilidade do banco.

| Sonda | Resposta esperada | Resultado do adaptador |
| --- | --- | --- |
| `GET /health` | 200 com `status=ok` | `.healthy` |
| `GET /ready` | 200 com `status=ready` | `.ready` |
| `GET /ready` | 503 com `code=not_ready` e `requestId` igual ao cabeçalho | `.notReady` |
| `GET /v1/system/info` | 200 com `apiVersion=v1` | `.information(apiVersion: "v1")` |

## Login e perfil na cópia local

Na cópia local, o app integra a sessão Firebase com Apple e Google ao [perfil da API](../api/README.md#conta-autenticada). O registro de implementação cita `ProfileSession`, `AccountProfileService` e `HTTPAccountClient` para a sessão, as operações de perfil e o transporte HTTP. O aviso de indisponibilidade dos botões pertencia à primeira interface da etapa 02. Para a versão integrada, use contas de teste e siga as [verificações de login, isolamento e exclusão](CONTINUACAO.md#próximas-verificações).

Na exclusão, confira separadamente a remoção do perfil, a revogação da autorização da Apple quando aplicável e a remoção da identidade Firebase. Uma falha entre essas operações pode exigir retomada.

## Módulos e transporte

Mantenha o sentido das dependências `Fluera → LearningData → LearningCore`. O app também conhece as interfaces de `LearningCore`.

| Parte | Responsabilidade |
| --- | --- |
| `Fluera` | Interface, composição, configuração e sessão do usuário |
| `LearningCore` | Contratos e resultados de domínio, sem dependência de interface ou rede |
| `LearningData` | Adaptadores HTTP e conversão das respostas para tipos do núcleo |
| Testes do pacote | Contrato e transporte com respostas injetadas |
| Testes do app | Composição no host e integração conforme o scheme |

Na fundação, o transporte de diagnóstico abria uma sessão efêmera no primeiro uso, sem cache, cookies, credenciais salvas ou redirecionamentos. Limitava respostas a 512 KiB, com 8 s por solicitação e 15 s por recurso. Leituras GET podiam ter até três novas tentativas em falhas transitórias, com atraso exponencial e respeito a `Retry-After`. Esperas acima de 60 s encerravam a tentativa e preservavam a restrição pelo prazo indicado. Não estenda essas regras automaticamente às escritas de conta.

## Configuração local e aparelho

- Confira as referências do target antes de trocar de máquina. Preserve configurações locais de assinatura e arquivos pessoais, como `Local.xcconfig` e `GoogleService-Info.plist`. Não inclua credenciais administrativas no app.
- No iPhone físico, `localhost` aponta para o telefone. Use uma origem HTTPS com certificado confiável e mantenha o banco privado. Para assinar em aparelho, confirme o time e o identificador do app.
- Se a revisão usar as variáveis da fundação, defina apenas esquema, host e porta opcional na origem. A versão da API faz parte da rota. O exemplo usa uma variável de barra para evitar o início de comentário em `.xcconfig`.

```xcconfig
DEVELOPMENT_TEAM = SEU_TIME
FLUERA_ID = br.com.seudominio.fluera
FLUERA_DEBUG_API = https:$(FLUERA_SLASH)$(FLUERA_SLASH)seu-host.example
```

## Verificação estrutural

Quando disponível e compatível com a árvore selecionada, `python3 scripts/check_xcode.py` confere referências, fontes, recursos, dependências e schemes. Use `plutil -lint` nos arquivos do projeto e de configuração da revisão em uso. Essas verificações complementam a compilação e os testes no Xcode.
