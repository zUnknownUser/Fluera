# Fluera · Estado da entrega e próximos passos

O backend de contas foi publicado em `master` no commit `b046e26`. A migração 002 foi aplicada no Railway. O iOS reorganizado foi publicado em `3345ffd`. **O login de ponta a ponta e o CRUD de conta ainda não foram validados.**

## O que está disponível

| Área | Estado confirmado | Limite da evidência |
| --- | --- | --- |
| Repositório | Esta revisão inclui o backend de contas e o iOS reorganizado | Configurações locais e credenciais não são versionadas; as integrações reais ainda precisam de validação |
| Railway | Serviço ativo. `GET /ready` respondeu 200 e `GET /v1/account` sem token respondeu 401 | Os retornos confirmam prontidão e recusa sem token. Falta testar o acesso ao perfil com uma identidade real |
| PostgreSQL | Migração `002_accounts.sql` aplicada no Railway. O deploy `7761f635` registrou `db.migration` com `version=2` e `applied=1`. O deploy `410f79bb` registrou `version=2` e `applied=0` | A segunda execução manteve a [versão 2](BANCO.md#versão-2-confirmada-no-railway) sem aplicar novas migrações |
| iOS | Esta revisão inclui a Home, o Perfil e as opções de aparência. O app está configurado para usar o Railway | Os testes locais usam dublês para perfil e autenticação. Conversação tem um cenário de aeroporto. Os demais módulos abrem prévias |

## Conversação

Em 17/12/2026, `origin/master` recebeu a rota de texto `POST /v1/conversation/turn` em `548ab9f`. A CI passou. No Railway, a prontidão respondeu 200 e o POST de texto com JSON válido e sem token respondeu 401. Naquela revisão, a rota de voz ainda estava ausente e um GET para o caminho de voz recebeu 404.

**Revisão de voz e iOS em `master`, baseada em `548ab9f`.** O trabalho iniciado em `617e0ae` foi conciliado com a publicação de texto. Esta revisão adiciona `POST /v1/conversation/voice`, o cliente iOS, a configuração do Compose e os testes. A OpenAI produz o diálogo e a avaliação. A ElevenLabs sintetiza as novas falas com a voz Lucy. As 12 gravações incluídas no app foram geradas separadamente. Ouvir a abertura não confirma a síntese no Railway.

- A [prática no iOS](XCODE.md#conversação) oferece **Você perdeu seu voo**, a variante com o voo direto lotado, conversa livre, prática guiada offline, ajuda progressiva, avaliação, repetição de um trecho e progresso por habilidade neste dispositivo. O backend não grava falas nem exige nova migração.
- Em Docker local, passaram 28 testes unitários da API com 305 asserções e 8 de integração com 75 asserções. A integração inclui Jetty e PostgreSQL descartável. Firebase e os provedores de texto e voz foram simulados.
- No macOS 27.2.1 arm64 com Xcode 27.0, os 26 testes do pacote Swift passaram em Debug e Release. A verificação de referências do Xcode passou. O teste isolado de recusa de redirecionamento excedeu o prazo e uma repetição foi interrompida antes da correção do transporte. Ambas as suítes finais incluem a verificação corrigida.
- No iPhone 16 simulado com iOS 27.0, o scheme `FlueraIntegration` passou nos 36 testes, sem ignorados. A suíte conferiu a leitura dos 12 WAV, a abertura sem nova síntese e a seleção da voz feminina de reserva. O teste `testRunningAPIAndDatabase` executou e passou com as sondas de saúde, prontidão e versão na origem configurada. Uma compilação intermediária falhou por isolamento do usuário do Firebase no Swift 6. A composição foi corrigida antes da rodada final. O teste do progresso por conta passou do app para o pacote Swift junto com a implementação de persistência.
- A interface foi testada em um app temporário com falas simuladas. O roteiro exerceu as duas variantes, a repetição com a sugestão, o progresso, o treino isolado, a legenda, as pistas, o erro de rede com texto preservado e a repetição lenta de um WAV de teste. Os processos de teste suspensos à espera do depurador precisaram ser retomados. O Xcode alertou sobre a ativação do áudio na thread principal. Após mover a preparação e os controles do player para a fila de áudio, o teste específico de repetição, pausa, retomada e interrupção pelo teclado passou sem esse aviso.

### Continuidade da voz de Maya

Em 17/12/2026, o commit `880bfcf` de `master` entrou em produção no deploy `c9d6513b`. O primeiro build da CI parou com HTTP 429 do Maven Central. A repetição passou e a implantação foi iniciada a partir do mesmo commit. O Railway respondeu 200 em `/ready` e 401 nas duas rotas de conversa sem token. Em seguida, houve dois turnos autenticados com HTTP 200 e duas solicitações de voz com 503. O diagnóstico com uma frase fictícia identificou HTTP 402 e `paid_plan_required` para a voz da biblioteca. Isso explica a mudança para a voz do sistema após a abertura.

A correção baseada em `880bfcf` preserva a identidade da personagem e permite [repetir só o áudio](XCODE.md#conversação). O servidor registra a [categoria da falha](RAILWAY.md#estado-do-serviço) sem o conteúdo da conversa. No macOS, o scheme `FlueraIntegration` passou em 37 testes no iPhone 16 simulado, incluindo as sondas públicas e a recuperação com síntese simulada. Um teste de interface isolado também confirmou que a legenda oculta volta quando a síntese falha. Ao tentar de novo, foi possível ouvir, pausar e retomar a resposta. No Docker local passaram 28 testes unitários com 305 asserções e 8 de integração com 80 asserções, incluindo a resposta de pagamento exigido.

Para confirmar a voz remota, confira o [acesso da conta à biblioteca](../api/README.md#configuração-e-limites) e teste duas respostas inéditas seguidas com uma sessão autorizada. Verifique HTTP 200 e a mesma voz nas duas falas. A abertura, as respostas de texto e os testes com dublês não confirmam essa síntese.

## Home do iOS

Na entrega de 17/12/2026, baseada em `3345ffd` de `master`, a sessão autenticada abre a [Home](XCODE.md#login-home-e-perfil). O cabeçalho leva ao Perfil. A seção **Próximo passo** reflete o estado do perfil, e o carrossel destaca um dos cinco módulos por vez. Naquela entrega, os cinco módulos ainda eram prévias.

A interface ganhou abertura animada, avisos de sucesso em vidro, temas Claro, Escuro e Sistema, seis ícones e confirmação por pressão prolongada para excluir o perfil ou a conta. As preferências são locais. Consulte o [roteiro de aparência e confirmações](XCODE.md#aparência-e-confirmações).

- No macOS 27.2.1 arm64 com Xcode 27.0, passaram os 23 testes selecionados pelo scheme `Fluera` no iPhone 16 simulado com iOS 27.0. Nenhum dos selecionados foi ignorado. O scheme exclui `ServiceIntegrationTests`. Não houve teste com o Railway nesta rodada.
- Um teste de interface em uma prévia temporária isolada verificou o aviso de edição, os três temas, a troca e a reabertura do seletor de ícones, o cancelamento da exclusão de conta e a diferença entre toque curto e pressão contínua na exclusão de um perfil fictício. As primeiras tentativas encontraram o alerta nativo de troca de ícone e a sobreposição do aviso de sucesso. A repetição passou após os ajustes. A abertura a frio foi conferida em gravação.
- O simulador exigiu retomar processos de teste suspensos à espera do depurador. O [verificador estrutural](XCODE.md#verificação-estrutural) passou após a correção dos caminhos de fontes e da referência aos entitlements. Também confere os ícones e a cor de abertura em Debug e Release.

Em uma rodada anterior da Home, passaram 9 testes do pacote `Learning` e 19 testes do app no iPhone 17 simulado. A prévia isolada daquela rodada verificou a navegação dos cinco módulos e o acesso ao Perfil.

## Conta e identidade

Na entrega de 17/12/2026, sobre `a16934d` de `master`, o Perfil passou a exibir os dados da conta Firebase e a permitir a [troca de senha](XCODE.md#dados-de-acesso-e-troca-de-senha) para acessos por e-mail e senha. A alteração exige reautenticação com a senha atual. A validação com uma conta de teste real continua pendente.

No macOS 27.2.1 com Xcode 27.0, os 25 testes selecionados pelo scheme `Fluera` passaram no iPhone 16 simulado com iOS 27.0, sem falhas ou testes ignorados. Os dois novos testes de troca de senha usaram um serviço simulado. O scheme exclui `ServiceIntegrationTests`.

A [API](../api/README.md) implementa GET, POST, PUT e DELETE em `/v1/account`. O perfil pertence ao UID do token Firebase verificado. O DELETE remove somente o perfil no PostgreSQL.

O iOS integra sessão Firebase, entrada com Apple e Google e acesso ao perfil. A exclusão completa envolve reautenticação, remoção do perfil, revogação da autorização da Apple quando aplicável e exclusão da identidade Firebase. Essas ações não formam uma única transação. Uma falha intermediária pode deixar o perfil e a identidade em estados diferentes.

## Próximas verificações

1. Confirmar o ambiente de teste e a correspondência entre o projeto Firebase do cliente e o do verificador do servidor, sem expor credenciais. Para consultar as evidências da implantação, veja [Railway](RAILWAY.md) e [banco](BANCO.md).
2. Repetir a [suíte do Xcode](XCODE.md#pacote-swift-e-app) e, com uma conta de teste autorizada, conferir o [percurso da Home](XCODE.md#login-home-e-perfil). Em aparelho físico, testar também a troca de ícones, o modo Sistema, o VoiceOver e as opções de redução de movimento e transparência.
3. Em ambiente autorizado com contas de teste, verificar login real com Apple e Google, criação, leitura e atualização do perfil. Usar duas identidades para testar isolamento. Verificar também tokens expirados ou revogados.
4. Com contas descartáveis, conferir a exclusão e a retomada após falha parcial. Registrar separadamente o resultado no banco e no provedor de identidade, sem salvar tokens ou dados pessoais.
5. Antes de retomar em outra máquina, conferir a revisão e configurar os arquivos locais necessários sem versionar credenciais.

## Evidências anteriores

- A [fundação técnica](ESTADO-DA-FUNDACAO.md) registra o ensaio local de diagnóstico no Windows e no Mac, anterior ao CRUD.
- A CI do backend passou em `582df3d` com testes unitários, integração e build da imagem. O Railway já respondia à sonda de prontidão nessa revisão. Não há resultado de CI registrado aqui para `b046e26`.
- Em PostgreSQL 16 efêmero local, a migração chegou à versão 2. Nos ensaios locais do CRUD, passaram 19 testes unitários com 155 asserções e 7 de integração com 45 asserções. A integração usou HTTP, PostgreSQL e um verificador de identidade simulado.
- No iOS, houve build Debug e abertura no simulador iPhone 17 com iOS 27.0, além de `build-for-testing` e testes isolados com dublês. A execução de `xcodebuild test` que se seguiu foi interrompida. A rodada de 17/12/2026 terminou com sucesso.

Consulte o [README](../README.md) para iniciar o ambiente e o [AGENTS](../AGENTS.md) para as instruções de trabalho.

## Mundo social - 18/12/2026

A praça 3D, presença autenticada e cliente de voz foram preparados junto com testes e [limites operacionais](MUNDO-SOCIAL.md). A API passou 33 testes e 358 asserções offline, incluindo WebSocket local com verificador simulado. O build-for-testing iOS passou para iPhone 17 simulado; o serviço de instrumentação impediu a execução de XCTest. O retry de presença foi verificado isoladamente em Swift. Validação com Firebase, dispositivos reais e mídia ponta a ponta ainda é necessária. A voz depende de um servidor LiveKit e configuração segura que ainda não foram provisionados nesta entrega.
