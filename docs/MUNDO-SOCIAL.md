# Mundo social presença

A cena SceneKit e o cliente iOS estão integrados à Home. O controle direcional pode ser mantido pressionado. A presença usa o mesmo `FlueraAPIBaseURL` HTTPS do app, convertendo-o para WSS e acrescentando `/v1/social/world`. O handshake envia o ID token Firebase no cabeçalho Authorization, nunca na URL. Sem conta, configuração ou serviço disponível, a cena permanece em prévia local; a interface indica o estado.

A API mantém uma praça efêmera por instância. Cada conexão recebe um UUID de sessão aleatório e um snapshot; entradas, movimentos e saídas são difundidos sem o UID Firebase. O servidor limita a sala a 24 conexões e a duas por UID, valida coordenadas e ângulo e limita a frequência dos movimentos. O cliente envia posição periodicamente e reconecta com atraso exponencial e variação aleatória, limitado a 30 segundos; uma conexão estável reinicia a sequência. Nada é persistido.

## Validação

Em `api`, `clojure -M:test` inclui testes de validação e um teste de WebSocket local real com duas conexões. O teste local substitui a verificação Firebase e não comprova autenticação ou conectividade no ambiente implantado. O projeto iOS pode ser compilado com o esquema Fluera para um simulador.

## Antes de disponibilizar

A presença ainda precisa ser validada no ambiente implantado e entre dispositivos reais. O proxy deve suportar upgrade WebSocket e WSS na mesma origem configurada no app; autenticação Firebase e encaminhamento precisam ser testados ponta a ponta. O estado em memória não é compartilhado entre réplicas: instâncias diferentes veem praças diferentes, e reinícios desconectam usuários. Para escala ou múltiplas réplicas, substituir isso por um serviço de salas apropriado e definir controles de capacidade, moderação e observabilidade. A autorização é verificada no handshake; expiração/revogação de sessões longas precisa de política adicional.

## Voz coletiva

O cliente usa o LiveKit Swift SDK 2.21.0. Entrar na voz é uma ação explícita: a conexão começa sem publicar o microfone; ativar e silenciar são ações separadas. Sair, fechar a cena ou colocar o app em segundo plano desconecta. A voz é coletiva na praça, não espacial nem baseada em proximidade.

`POST /v1/social/voice` exige Firebase e corpo JSON `{}`. A API emite JWT HS256 de dez minutos com identidade aleatória, sala fixa `fluera-social-plaza`, assinatura e escopo de somente microfone. Não colocar a chave ou o segredo no app. O ticket tem `Cache-Control: no-store`. Um limite por UID por instância reduz emissão repetida, mas não substitui limites compartilhados, moderação ou controles operacionais.

Um servidor LiveKit compatível, com TLS e capacidade adequada, ainda precisa ser provisionado e testado. Configurar apenas no servidor as variáveis `LIVEKIT_URL` (WSS), `LIVEKIT_API_KEY` e `LIVEKIT_API_SECRET` usando um gerenciador de segredos. Sem configuração segura a API retorna 503 e a interface informa indisponibilidade. Nenhuma infraestrutura de mídia foi criada ou implantada aqui.

Antes da disponibilização: validar conexão, microfone, silenciamento, interrupções e saída em dois dispositivos reais e redes diferentes, inclusive reconexões, permissões negadas e queda do serviço. Rever limites, privacidade, moderação e abuso. O teste da API verifica autenticação, assinatura, escopo, expiração e limites; não é uma prova de mídia ponta a ponta. A presença permanece restrita a uma instância, independentemente da sala de voz.
