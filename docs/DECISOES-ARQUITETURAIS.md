# Decisões arquiteturais · Fluera

Etapa 02 · 16/12/2026. Estas decisões cobrem o ambiente de desenvolvimento e as verificações técnicas. Não estabelecem requisitos de produto.

## 01 · Um processo HTTP e um comando de migração

Um monólito modular permite validar chamadas e medir latência sem dependências de outros serviços além do PostgreSQL. O servidor, o migrador e os testes usam o mesmo `deps.edn`. As configurações de encerramento e os limites de memória precisam caber em cada instância. Uma fronteira de processo adicional ficaria para depois de existir uma necessidade operacional medida.

## 02 · Domínio funcional, efeitos nas bordas

O núcleo técnico projeta mapas imutáveis. A camada HTTP conhece funções de consulta e medição injetadas pelo Integrant. Não existe módulo funcional aprovado, portanto não foram criados namespaces vazios de domínio, `modules` ou `shared`. Quando um módulo existir, seu núcleo permanecerá independente de Ring, JDBC e componentes globais. O [fluxo HTTP](ARQUITETURA-BACKEND.md) documenta o sentido das dependências.

A árvore de inicialização é definida em código. Isso permite validar as variáveis antes de aceitar tráfego e testar a limpeza após inicialização parcial. A composição precisa ser atualizada quando um novo recurso com ciclo de vida próprio for introduzido.

## 03 · Contrato público pequeno e versionado

As rotas de manutenção `/health` e `/ready` são estáveis e independentes da versão do cliente. O BFF publica `/v1/system/info`. A descrição [OpenAPI](../api/resources/openapi.json) fica no classpath da API, que deve funcionar como diretório independente. O teste compara rotas, exemplos e códigos de erro. Os validadores Malli e o arquivo OpenAPI são escritos separadamente, por isso cada mudança exige revisar ambos. O app também tem testes do adaptador e um scheme para validar o serviço real.

A prontidão faz uma consulta real a cada chamada. Uma falha do PostgreSQL deve retirar a instância do tráfego dependente do banco sem provocar um reinício do processo saudável. A rota mede conexão e resposta a uma consulta simples. A atualização do schema depende do pré-deploy.

## 04 · PostgreSQL e histórico transacional explícito

HikariCP limita a quantidade de conexões. O acesso síncrono com next.jdbc simplifica a gestão de transações. Uma espera longa pelo pool consome threads HTTP, então a aquisição, a consulta e a leitura de rede têm limites independentes. Ajustes de tamanho exigem medidas de espera e capacidade do servidor Postgres.

As migrações ficam em `api/resources/migrations/` para leitura pelo classpath. Uma lista explícita, hash SHA-256, transação e lock consultivo protegem o histórico. A única alteração ativa cria a tabela de controle. Os dois rascunhos herdados foram preservados em `api/deferred/` e excluídos da imagem. O mecanismo atual pressupõe alterações pequenas e transacionais. Operações longas ou fora de transação requerem um plano próprio.

## 05 · Telemetria local e custos de observação

Uma janela limitada por rota gera p50, p95 e p99 sem coletor externo. Os dados são locais ao processo. A saída JSON tem uma escrita sincronizada por linha para preservar a correlação sob concorrência. Caso o destino dos logs se torne o gargalo, medir a fila e o tempo de escrita antes de adotar amostragem ou transporte assíncrono. Os avisos das bibliotecas podem aparecer em stderr.

## 06 · iOS nativo com pacote Swift local

O projeto `Fluera.xcodeproj` contém o app e o alvo de testes. `LearningCore` declara tipos técnicos e a interface `SystemProbing`. `LearningData` adapta URLSession e transforma respostas em valores do núcleo. A aplicação seleciona as implementações. O pacote não depende de bibliotecas externas e não há alvo de produto adicional. O custo de manter o projeto nativo é conferir a associação dos arquivos ao target. [O verificador](../scripts/check_xcode.py) cobre parte desse trabalho, com a compilação reservada ao Mac.

O transporte abre URLSession no primeiro uso, restringe HTTP a loopback em Debug e recusa redirecionamentos. O app pode iniciar com a origem vazia. O esquema de integração é explícito para que as suítes locais sejam independentes de rede.

## 07 · Versões, distribuição e limites

As versões diretas estão fixadas no [manifesto da JVM](../api/deps.edn). A execução local foi feita com Java 17. A imagem usa Java 21. Os testes de integração exercitam a compatibilidade da árvore de dependências na JVM local.

| Escolha | Motivo |
| --- | --- |
| [Clojure 1.12.8](https://clojure.org/releases/downloads) e [Integrant 1.0.1](https://clojars.org/integrant) | Runtime estável e montagem explícita com encerramento em ordem inversa |
| [Ring Jetty 1.15.6](https://clojars.org/ring/ring-jetty-adapter), Reitit e Malli | Adaptador HTTP, seleção de rotas e validação de dados nas bordas |
| Jsonista | Serialização JSON única no HTTP, nos testes de contrato e nos logs |
| [next.jdbc](https://clojars.org/com.github.seancorfield/next.jdbc), HikariCP e driver PostgreSQL | Consultas, transações, reuso de conexões e implementação JDBC do PostgreSQL |
| SLF4J Simple | Saída dos diagnósticos de bibliotecas JVM sem um sistema adicional de logging |
| Python 3.10+ e biblioteca padrão | Verificação de arquivos do Xcode e carga reproduzível sem dependência de execução no app ou no backend |

A imagem resolve as dependências em uma etapa do Dockerfile e executa os fontes em outra. Não há compilação antecipada de Clojure. Isso simplifica a imagem e mantém custo de carregamento de namespaces no início do processo. As tags fixas devem ser revistas periodicamente. Para serviços novos, a [mudança de configuração do Railway](https://docs.railway.com/infrastructure-as-code) torna necessário configurar os valores pelo painel ou por IaC atual. O guia [Railway](RAILWAY.md) descreve o caminho pelo painel sem provisionar recursos.
