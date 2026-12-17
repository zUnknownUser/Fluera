# Fluera · Estado da entrega e próximos passos

O backend de contas foi publicado em `master` no commit `b046e26`. A migração 002 foi aplicada no Railway. A versão reorganizada do iOS existe apenas na máquina de desenvolvimento. **A autenticação real e o CRUD de ponta a ponta ainda não foram validados.**

## O que está disponível

| Área | Estado confirmado | Limite da evidência |
| --- | --- | --- |
| Repositório | `b046e26` inclui o CRUD de `/v1/account` e a migração `002_accounts.sql` | Um clone dessa revisão não inclui a reorganização local do iOS nem a configuração do app para usar o Railway |
| Railway | Serviço ativo. `GET /ready` respondeu 200 e `GET /v1/account` sem token respondeu 401 | Os retornos confirmam prontidão e recusa sem token. Falta testar o acesso ao perfil com uma identidade real |
| PostgreSQL | Migração `002_accounts.sql` aplicada no Railway. O deploy `7761f635` registrou `db.migration` com `version=2` e `applied=1`. O deploy `410f79bb` registrou `version=2` e `applied=0` | A segunda execução manteve a [versão 2](BANCO.md#versão-2-confirmada-no-railway) sem aplicar novas migrações |
| iOS local | App reorganizado e configurado para usar o Railway. Os 9 testes do pacote Swift passaram | A execução de `xcodebuild test` foi interrompida. A suíte do app permanece sem resultado conclusivo nessa revisão |

## Conta e identidade

A [API](../api/README.md) implementa GET, POST, PUT e DELETE em `/v1/account`. O perfil pertence ao UID do token Firebase verificado. O DELETE remove somente o perfil no PostgreSQL.

O trabalho local no iOS integra sessão Firebase, entrada com Apple e Google e acesso ao perfil. A exclusão completa envolve reautenticação, remoção do perfil, revogação da autorização da Apple quando aplicável e exclusão da identidade Firebase. Essas ações não formam uma única transação. Uma falha intermediária pode deixar o perfil e a identidade em estados diferentes.

## Próximas verificações

1. Confirmar o ambiente de teste e a correspondência entre o projeto Firebase do cliente e o do verificador do servidor, sem expor credenciais. Para consultar as evidências da implantação, veja [Railway](RAILWAY.md) e [banco](BANCO.md).
2. Na cópia iOS correta, confirmar o destino da API e concluir a [suíte do Xcode](XCODE.md). Registrar a revisão, o destino e quantos testes passaram, falharam ou foram ignorados.
3. Em ambiente autorizado com contas de teste, verificar login real com Apple e Google, criação, leitura e atualização do perfil. Usar duas identidades para testar isolamento. Verificar também tokens expirados ou revogados.
4. Com contas descartáveis, conferir a exclusão e a retomada após falha parcial. Registrar separadamente o resultado no banco e no provedor de identidade, sem salvar tokens ou dados pessoais.
5. Antes de retomar em outra máquina, verificar se o iOS local foi entregue e em qual revisão. Preservar o trabalho local até essa conferência.

## Evidências anteriores

- A [fundação técnica](ESTADO-DA-FUNDACAO.md) registra o ensaio local de diagnóstico no Windows e no Mac, anterior ao CRUD.
- A CI do backend passou em `582df3d` com testes unitários, integração e build da imagem. O Railway já respondia à sonda de prontidão nessa revisão. Não há resultado de CI registrado aqui para `b046e26`.
- Em PostgreSQL 16 efêmero local, a migração chegou à versão 2. Nos ensaios locais do CRUD, passaram 19 testes unitários com 155 asserções e 7 de integração com 45 asserções. A integração usou HTTP, PostgreSQL e um verificador de identidade simulado.
- No iOS, houve build Debug e abertura no simulador iPhone 17 com iOS 27.0, além de `build-for-testing` e testes isolados com dublês. Esses resultados são anteriores à execução interrompida.

Consulte o [README](../README.md) para iniciar o ambiente e o [AGENTS](../AGENTS.md) para as instruções de trabalho.
