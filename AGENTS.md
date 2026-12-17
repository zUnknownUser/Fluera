# Fluera · Instruções para o Codex

Estas regras valem para todo o repositório, tanto no Windows quanto no macOS.

## Início obrigatório de cada sessão

1. Identifique o sistema operacional e a raiz do projeto. Confira a branch, o último commit e as alterações locais com `git status -sb`, `git log -1 --oneline`, `git diff` e `git diff --cached`. Preserve o trabalho existente.
2. Antes de planejar ou editar, leia integralmente os oito documentos abaixo na revisão em uso. Reconstrua o contexto a partir do repositório e do pedido atual, sem depender de conversas anteriores.
3. Compare o estado documentado com os arquivos da área afetada. Se houver divergência, registre o que conseguiu verificar e esclareça apenas as decisões que afetem o escopo. Continue as partes independentes.

| Ordem | Leitura | O que consultar |
| --- | --- | --- |
| 1 | [README.md](README.md) | Entrada do projeto e execução local |
| 2 | [Estado da fundação](docs/ESTADO-DA-FUNDACAO.md) | Etapa, evidências, riscos e próxima validação |
| 3 | [Decisões arquiteturais](docs/DECISOES-ARQUITETURAIS.md) | Restrições e motivos das escolhas |
| 4 | [Arquitetura do backend](docs/ARQUITETURA-BACKEND.md) | Camadas, dependências e fluxo HTTP |
| 5 | [Xcode](docs/XCODE.md) | Módulos Swift, schemes, assinatura e testes |
| 6 | [API](api/README.md) | Contrato, ambiente e comandos do servidor |
| 7 | [Banco](docs/BANCO.md) | Isolamento, migrações e recuperação |
| 8 | [Railway](docs/RAILWAY.md) | Contêineres, carga e operação |

## Escopo e arquitetura

**Etapa 02 implementada, com validações pendentes no Mac. Funcionalidades de produto ainda não estão autorizadas.** A janela vazia é intencional. Aguarde especificação e autorização explícitas antes de criar telas, jornadas, conteúdo, regras de negócio ou estruturas de dados de produto. Mantenha os rascunhos de `api/deferred/` fora das migrações ativas.

- Trabalhe apenas no escopo solicitado. Uma pendência ou um procedimento documentado não autoriza iniciar outra etapa, publicar o serviço ou provisionar recursos.
- Preserve as fronteiras entre `LearningCore`, `LearningData` e a composição do app. No monólito Clojure, mantenha o núcleo puro e injete os efeitos pelos adaptadores. Justifique mudanças de arquitetura no registro de decisões.
- Ao alterar um contrato autorizado, mantenha o [OpenAPI](api/resources/openapi.json), a validação do servidor, o cliente Swift e os testes correspondentes alinhados.

## Continuidade entre máquinas

- Confira se a revisão local corresponde à que foi entregue. Em um clone limpo de `master`, use `git pull --ff-only origin master` para retomar uma entrega publicada. Se houver divergência, preserve os dois históricos. Após atualizar, releia os documentos alterados.
- Use caminhos relativos à raiz, respeite a capitalização dos nomes e preserve as configurações locais de assinatura. Nunca versione `.env`, `Local.xcconfig`, credenciais, caches ou artefatos de build.
- Execute as verificações pertinentes disponíveis e respeite os builds reservados ao usuário. No Windows, diferencie inspeção estrutural de execução no Xcode. No Mac, siga o guia de Xcode e confirme que o teste de integração realmente executou antes de declarar validado o percurso iOS → API → PostgreSQL.

## Encerramento e atualização documental

1. Quando mudar o estado da entrega, atualize o [estado da fundação](docs/ESTADO-DA-FUNDACAO.md) com data, escopo concluído, ambiente, revisão testada, resultados reais, pendências e próxima ação reproduzível. Para verificações não executadas, indique o motivo e o comando ou a seção do guia correspondente.
2. Atualize o documento responsável por cada decisão, comando ou configuração alterada. Escreva em português brasileiro e use links relativos em vez de copiar procedimentos. Revise o aviso de escopo deste arquivo quando a etapa ou a autorização mudar.
3. Confira o diff final e os links. Respeite os limites de arquivos do pedido. Se uma atualização documental ficar fora do escopo, informe a pendência. Ao transferir o trabalho, identifique branch, commit e alterações ainda locais. Quando houver push autorizado, confirme que o hash remoto coincide com o entregue.
