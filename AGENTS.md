# Fluera · Instruções para o Codex

Estas regras valem para todo o repositório, tanto no Windows quanto no macOS.

## Início obrigatório de cada sessão

1. Respeite o escopo de leitura e escrita do pedido. As verificações do repositório abaixo se aplicam à árvore de trabalho disponível e autorizada.
2. Identifique o sistema operacional e a raiz do projeto. Confira a branch, o último commit e as alterações locais com `git status -sb`, `git log -1 --oneline`, `git diff` e `git diff --cached`. Preserve o trabalho existente.
3. Antes de planejar ou editar, leia os nove documentos abaixo na revisão em uso. Reconstrua o contexto a partir do pedido atual e do material disponível.
4. Compare o estado documentado com os arquivos da área afetada dentro do escopo pedido. Registre divergências e esclareça apenas decisões que afetem o escopo. Continue as partes independentes.

| Ordem | Leitura | O que consultar |
| --- | --- | --- |
| 1 | [README](README.md) | Entrada do projeto e execução local |
| 2 | [Continuação](docs/CONTINUACAO.md) | Entrega publicada, trabalho local, evidências e pendências |
| 3 | [Estado da fundação](docs/ESTADO-DA-FUNDACAO.md) | Histórico da etapa 02 e medições de referência |
| 4 | [Decisões arquiteturais](docs/DECISOES-ARQUITETURAIS.md) | Restrições e motivos das escolhas |
| 5 | [Arquitetura do backend](docs/ARQUITETURA-BACKEND.md) | Camadas, dependências e fluxo HTTP |
| 6 | [Xcode](docs/XCODE.md) | Módulos Swift, schemes, assinatura e testes |
| 7 | [API](api/README.md) | Contrato, ambiente e comandos do servidor |
| 8 | [Banco](docs/BANCO.md) | Isolamento, migrações e recuperação |
| 9 | [Railway](docs/RAILWAY.md) | Serviço ativo, contêineres, carga e operação |

## Escopo e arquitetura

Consulte [Continuação](docs/CONTINUACAO.md) para o estado do backend e do iOS. Um teste de prontidão ou uma recusa sem token não valida o login real. Mantenha os rascunhos de `api/deferred/` fora das migrações ativas.

- Trabalhe apenas no escopo solicitado. Uma pendência ou um procedimento documentado não autoriza iniciar outra etapa, publicar o serviço ou provisionar recursos.
- Preserve as fronteiras entre `LearningCore`, `LearningData` e a composição do app. No monólito Clojure, mantenha o núcleo puro e injete os efeitos pelos adaptadores. Justifique mudanças de arquitetura no registro de decisões.
- Nas telas com regras de negócio, siga o padrão VIP do Perfil e da Conversação. A cena monta as dependências, a view encaminha ações ao interactor e observa o presenter. Mantenha as regras reutilizáveis no núcleo e os detalhes de transporte e persistência nos adaptadores.
- Ao alterar um contrato autorizado, mantenha o contrato OpenAPI (`api/resources/openapi.json`), a validação do servidor, o cliente Swift e os testes correspondentes alinhados.

## Continuidade entre máquinas

- Confira quais alterações foram publicadas e quais existem apenas localmente. Quando o pedido incluir atualizar um clone limpo de `master`, use `git pull --ff-only origin master`. Se houver divergência, preserve os dois históricos. Após atualizar, releia os documentos alterados.
- Use caminhos relativos à raiz, respeite a capitalização dos nomes e preserve as configurações locais de assinatura. Nunca versione `.env`, `Local.xcconfig`, credenciais, caches ou artefatos de build.
- Execute as verificações pertinentes disponíveis e respeite os builds reservados ao usuário. No Windows, diferencie inspeção estrutural de execução no Xcode. No Mac, siga o guia de Xcode e confirme que o teste de integração realmente executou antes de declarar validado o percurso iOS → API → PostgreSQL.

## Encerramento e atualização documental

1. Quando mudar o estado da entrega, atualize [Continuação](docs/CONTINUACAO.md) com data, ambiente, revisão, alterações locais, resultados, pendências e próxima verificação reproduzível. Registre interrupções e testes ignorados separadamente. Preserve o [estado da fundação](docs/ESTADO-DA-FUNDACAO.md) como histórico da etapa 02.
2. Atualize o documento responsável por cada decisão, comando ou configuração alterada. Escreva em português brasileiro e use links relativos em vez de copiar procedimentos. Revise as orientações deste arquivo quando a etapa ou a autorização mudar.
3. Confira o diff final e os links. Respeite os limites de arquivos do pedido. Se uma atualização documental ficar fora do escopo, informe a pendência. Ao transferir o trabalho, identifique branch, commit e alterações ainda locais. Quando houver push autorizado, confirme que o hash remoto coincide com o entregue.
