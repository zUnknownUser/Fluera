# Fluera no Mac · iOS e testes

**Antes de abrir o projeto, identifique a revisão.** Esta revisão inclui o iOS reorganizado e configurado para acessar o Railway; arquivos locais e credenciais não são versionados. Consulte [Continuação](CONTINUACAO.md) para o estado e as validações pendentes.

O projeto referencia `ios/Fluera/GoogleService-Info.plist`, ignorado pelo Git. Forneça o arquivo localmente para configurar o Firebase. Consulte os [resultados da interface](CONTINUACAO.md#home-do-ios) para a execução mais recente. Os resultados da [etapa 02](ESTADO-DA-FUNDACAO.md) referem-se a outra revisão.

## Primeira execução

A fundação foi preparada para Swift 6, iPhone com iOS 17 ou posterior e Xcode 16 ou mais recente. Para o pacote no Mac, a referência é macOS 14 ou posterior. Confirme os requisitos das dependências da cópia selecionada. No Xcode, confira **Settings → Locations → Command Line Tools** e os runtimes instalados.

Nos exemplos, defina `PROJETO` com o caminho do projeto `.xcodeproj` da sua cópia e `PACOTE` com o diretório que contém o `Package.swift` de `Learning`. Use caminhos relativos à raiz dessa cópia. Os comandos não pressupõem uma organização de pastas comum às duas versões.

```bash
xcodebuild -version
xcodebuild -list -project "${PROJETO:?Informe o projeto desta cópia}"
xcrun simctl list devices available
open "$PROJETO"
```

O scheme **Fluera** abre o app com ⌘R e executa os testes do app com ⌘U, excluindo `ServiceIntegrationTests`. **FlueraIntegration** inclui também as sondas técnicas. Esses diagnósticos não cobrem o login.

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

## Login, Home e Perfil

`AuthSession` determina a tela inicial. Sem sessão, o app apresenta o login. Com sessão, a `HomeView` mantém uma `ProfileScene` compartilhada com o Perfil. O cabeçalho usa o primeiro nome salvo ou sugerido pelo provedor. Sem nome, exibe “Olá!”. Editar o campo sem salvar preserva a saudação anterior. O acesso ao [perfil da API](../api/README.md#conta-autenticada) continua em `AccountProfileService`.

Para verificar a interface com uma conta de teste autorizada, siga as [verificações de login e isolamento](CONTINUACAO.md#próximas-verificações).

1. Após entrar, confira **Próximo passo** e percorra os cinco módulos com gestos ou setas. O carrossel destaca um módulo por vez e indica sua posição.
2. Abra [Conversação](#conversação) e volte. Confira também as prévias de Histórias, Widgets, Profissões e Amigo virtual. Com tamanhos de texto muito grandes, os cinco módulos aparecem em uma coluna.
3. Abra **Meu perfil**, confira o nome e volte à Home. Verifique que **Sair** retorna ao login.

Na exclusão, confira separadamente a remoção do perfil, a revogação da autorização da Apple quando aplicável e a remoção da identidade Firebase. Uma falha entre essas operações pode exigir retomada.

### Conversação

O card **Conversação** e o atalho do perfil já criado abrem **Você perdeu seu voo**. O objetivo é remarcar uma viagem de Heathrow a Edimburgo com chegada antes das 18h. **Experimentar o voo lotado** troca a condição do voo direto.

- **Prática guiada offline** oferece duas respostas prontas por etapa. Percorra as três etapas, toque em **Treinar este trecho** e confira se a pergunta de Maya volta com o contexto anterior. Teste uma resposta diferente. Use o botão de gráfico para ver **Meu progresso** e praticar uma habilidade isolada.
- **Conversar com Maya** usa a [rota autenticada de conversação](../api/README.md#conversação). A abertura, a primeira pista e as gravações do roteiro estão no app. Envie uma resposta fictícia para obter uma nova fala de Maya. A cada envio seguem o histórico em texto da tentativa e os níveis de ajuda. Evite dados pessoais.
- Confira o aviso de voz gerada por IA. As duas aberturas e o roteiro usam gravações da Lucy incluídas no app. Para exercitar a [rota de voz](../api/README.md#voz-de-maya), ouça uma frase inédita em uma sessão autenticada. Confirme o retorno de áudio WAV e compare com a legenda. O app mantém em memória até 32 falas geradas, com limite total de 10 MiB por sessão. Repita a fala mais devagar e confira a reprodução a 80% da velocidade sem outra solicitação.
- Oculte a legenda e simule uma falha de síntese. A fala deve aparecer por escrito, sem troca para uma voz do sistema. Toque em **Tentar ouvir de novo** e confira que o app solicita apenas o áudio da mesma frase, sem criar outro turno. Verifique também a recuperação ao ouvir uma sugestão no resumo.
- Em aparelho, verifique a permissão de microfone e de reconhecimento de fala, em inglês. Teste também a recusa e a alternativa **Digitar**. O iOS prioriza a transcrição no aparelho e pode usar a Apple. A gravação para por toque ou após 55 segundos. Confira o texto e toque na seta para enviar. Teste pausas no meio da frase, repetição lenta, interrupção, legenda, ajuda em três níveis e retorno do segundo plano.
- Ao concluir, atingir dez respostas ou encerrar pelo menu após um envio, confira a avaliação de uma resposta real. Se houver gravação, ouça o trecho, compare com a sugestão e repita. O resumo se baseia no texto confirmado. O app não avalia pronúncia. Confira a separação do progresso entre contas e o controle de exclusão no gráfico.

A sessão descartada não grava novas habilidades. O melhor resultado de cada habilidade fica no aparelho por conta, distinguindo prática guiada, conversa com ajuda e conversa sem ajuda. Excluir a identidade pelo app remove esse progresso local. Apagar só o perfil no PostgreSQL mantém a identidade e o progresso.

### Dados de acesso e troca de senha

Em **Meu perfil → Seus dados de acesso**, confira o e-mail, o estado de verificação e os provedores vinculados à sessão Firebase. **Trocar senha** aparece quando há e-mail e o provedor de senha está vinculado. Para acessos exclusivos por Apple ou Google, a senha é gerenciada pelo provedor.

Com uma conta de teste autorizada, confirme que uma senha atual incorreta impede a alteração. Depois de uma troca bem-sucedida, saia e entre novamente com a nova senha. Os testes automáticos de `PasswordChangeTests` usam um serviço simulado.

### Aparência e confirmações

As preferências de aparência pertencem à instalação do app. O perfil no servidor continua guardando apenas o nome.

- Na abertura, o iOS usa a cor `LaunchBlue` de `UILaunchScreen` em Debug e Release. A animação do avião roda na primeira apresentação da raiz SwiftUI enquanto a sessão começa. Confira também **Reduzir Movimento**.
- Em **Meu perfil → Aparência → Tema**, alterne entre Claro, Escuro e Sistema. A paisagem deve acompanhar a escolha. Feche e abra o app para conferir a preferência salva em `fluera.appearance`.
- Em **Ícone do app**, deslize ou use as setas. Verifique se a prévia muda sem alterar o ícone instalado. Confirme com **Ativar ícone** e teste a volta ao padrão Céu azul. O app lê a seleção do iOS. O catálogo fornece `AppIcon` e cinco alternativas registradas no target. As prévias usam o desenho de `IconArtwork`.
- Ao criar, editar ou excluir o perfil, confira o aviso de sucesso e seu fechamento automático. O aviso usa Liquid Glass no iOS 26 ou posterior, material no iOS 17 e 18 e fundo opaco com **Reduzir Transparência**.
- Com dados fictícios ou uma conta descartável autorizada, abra cada confirmação. Cancelar ou soltar antes de 1,5 segundo deve preservar os dados. Com VoiceOver ou Controle Assistivo, use a confirmação em duas etapas. A exclusão de conta ainda exige reautenticação.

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

Execute `python3 scripts/check_xcode.py` na raiz. O script compara os caminhos das fontes Swift, incluindo as subpastas, com cada target. Confere referências, recursos, dependências, schemes, arquivo de entitlements, ícones e cor de abertura de Debug e Release. Use `plutil -lint` nos arquivos do projeto e de configuração da revisão em uso. Essas verificações complementam a compilação e os testes no Xcode.
