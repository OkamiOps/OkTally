<div align="center">

# OkTally

**Todas as cotas das suas assinaturas de IA na barra de menu do macOS — antes de bater no limite.**

[![Platform](https://img.shields.io/badge/plataforma-macOS%2026%2B-black?style=flat&logo=apple)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.9-F05138?style=flat&logo=swift&logoColor=white)](https://swift.org)
[![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF?style=flat)](https://developer.apple.com/xcode/swiftui/)
[![License](https://img.shields.io/badge/licen%C3%A7a-MIT-blue?style=flat)](LICENSE)
[![Release](https://img.shields.io/github/v/release/OkamiOps/OkTally?include_prereleases&style=flat&color=orange)](https://github.com/OkamiOps/OkTally/releases)
[![Tests](https://img.shields.io/badge/testes-1038%20passando-brightgreen?style=flat)](#desenvolvimento)
[![No telemetry](https://img.shields.io/badge/telemetria-nenhuma-success?style=flat)](#privacidade)

[English](README.md) | [Deutsch](README.de.md) | [Français](README.fr.md) | **Português (BR)**

<br />

<img src="docs/assets/menubar.png" width="260" alt="Barra de menu do OkTally com várias janelas de cota fixadas" />

<br />
<br />

<img src="docs/assets/popover.png" width="410" alt="Popover do OkTally com uma previsão expandida e barras compactas de ritmo para cada provedor e modelo renovável" />

<sub>Todos os screenshots usam dados de demonstração.</sub>

</div>

---

## Por que o OkTally

Ferramentas de IA por assinatura não avisam. A janela de 5 horas do Claude Code fecha no meio de um refactor, o teto semanal cai numa quinta-feira, e o primeiro sinal de problema é a mensagem *"você atingiu seu limite"*. Enquanto isso, a cota que você **tem** em outra assinatura fica parada, porque nada te mostra que ela existe.

O OkTally é um app **nativo de barra de menu do macOS** que mantém todas essas cotas visíveis de relance — uma faixa colorida na barra, um popover com o quadro completo, uma janela de visão geral com análise de uso, e uma notificação **antes** de acabar, não depois.

## Recursos num relance

| | Recurso | O que faz |
| :-: | --- | --- |
| 📌 | **Um número na barra** | Fixe quantas janelas quiser; a barra mostra o símbolo da marca e a *mais apertada*, colorida só quando aperta |
| ↕️ | **Ordem das contas** | Arraste a lista Contas nas Preferências; a mesma sequência vale na Visão geral, popover, notch e Análise |
| 🕳️ | **Painel no notch** | Na tela embutida do MacBook, um painel preto abraçando o notch: uma cota escolhida em cada asa quando discreto, cotas completas no hover, popover no clique |
| 🎯 | **Popover gargalo-primeiro** | A cota com maior risco ganha uma previsão expandida; as linhas densas de provedor/modelo mantêm seu próprio pace compacto abaixo |
| 📈 | **Previsão de pace em 24h** | Limites semanais e mensais comparam seu ritmo recente com a renovação e dizem se é preciso reduzir, manter ou usar mais |
| 🪟 | **Janela Visão geral** | Sidebar, KPIs (provedores · gargalo · custo estimado), barras em cápsula por janela, tendência de 7 dias por provedor |
| 📊 | **Aba Análise** | Estatísticas de tokens + heatmap estilo GitHub, agregando Cursor, Devin, Codex, Claude Code e OpenCode — streaks, pico diário, hoje/ontem/30 dias e custo conhecido, guardados para sempre |
| 🔔 | **Alertas configuráveis** | Aviso até um dia antes de uma cota acabar, dizendo quem ainda tem sobra, mais notificações em 70/90/100% (você escolhe) e limite de saldo baixo em USD — uma vez por cruzamento, não por poll |
| 🤖 | **Cotas para os seus agentes** | O comando `oktally`, que vem no app, diz ao Claude Code, ao Codex e a outros agentes qual conta gastar — [veja abaixo](#para-agentes-de-ia) |
| 💰 | **Custo estimado** | Custo medido pelo provedor/local onde existe, mais equivalência de API claramente marcada pela tabela pública do OpenRouter |
| 🧲 | **Detecção zero-config** | Cursor, GrokBot, GitHub Copilot, Antigravity e Devin são detectados dos logins que já existem no seu Mac — nada para colar |
| 🔐 | **Segredos só no Keychain** | Tokens OAuth e chaves de API nunca ficam em texto puro; tudo roda localmente |

## A janela Visão geral

<div align="center">
<img src="docs/assets/overview.png" width="640" alt="Janela Visão geral com KPIs e cards gargalo-primeiro" />
</div>

Abra pelo popover ("Visão geral"). A sidebar lista cada provedor com um dot de status ao vivo; a área principal começa pelo gargalo atual e pela saúde da frota, depois transforma cada janela de cota em um cartão colorido por pressão, agrupado entre observação, confortáveis e saldos. Em janelas largas vira uma grade compacta de cartões, não uma tabela longa.

## A aba Análise

<div align="center">
<img src="docs/assets/analytics.png" width="560" alt="Aba Análise com chips de estatísticas e heatmap de uso" />
</div>

Um painel que responde *"quanto eu realmente uso?"* em todas as fontes que expõem tokens:

| Fonte | De onde vêm os números | Observações |
| --- | --- | --- |
| **Codex** | API de estatísticas da conta (ChatGPT) | Tokens lifetime reais, tarefa mais longa, streaks |
| **Claude Code** | Transcritos locais (`~/.claude/projects`) | Cache incremental; breakdown por modelo/cache alimenta custo equivalente de API |
| **OpenCode** | Banco local de sessões | Tokens por dia incluindo cache/reasoning, mais o custo que o próprio OpenCode registrou |
| **Cursor** | API de dashboard do Cursor | Tokens diários da janela detalhada recente (inclui categorias GrokBot) e custo de uso do ciclo |
| **Devin** | Métricas de geração do `sessions.db` local | Tokens medidos de input/output/cache sem somar total de contexto duas vezes |

A aba **Análise** soma todas as fontes de tokens num único heatmap + chips (total, pico diário, streak atual/maior, hoje, ontem, 30 dias), com recorte por provedor abaixo. Números locais e reportados são fatos medidos onde existem; equivalência de API é marcada como estimativa — nada é apresentado como fatura da assinatura.

A página do provedor também não fica vazia quando não há tokens. Se só existirem snapshots de cota, o OkTally deriva uma tendência honesta de consumo em pontos percentuais a partir do histórico gravado na máquina e mostra um heatmap de oito semanas. Cota nunca vira token falso.

Os totais diários são salvos a cada leitura e nunca descartados, então o heatmap mantém os dias que a fonte já esqueceu: o Claude Code apaga conversas de terminal após 30 dias por padrão, e o Cursor só responde pelos últimos 35.

## Para agentes de IA

O app traz um comando que imprime o que o menu mostra, para agentes e scripts:

```console
$ /Applications/OkTally.app/Contents/Helpers/oktally
AI subscription quotas from OkTally, updated 12s ago. Most left first.

   97%  SuperGrok    Weekly 97%, renews in 3d 4h
   88%  Codex        5h session 100%, renews in 4h 10m | Weekly 88%, renews in 5d 1h
   41%  Claude Code  Weekly 41%, renews in 1d 3h
                     warning: Weekly runs out in about 14h at the current pace, before it renews
$12.40  OpenRouter
```

**Preferências → Geral → Sistema → Copiar instrução** dá o parágrafo para colar no `CLAUDE.md` ou no `AGENTS.md`, e os agentes passam a consultar antes de escolher um modelo. `--json` imprime os mesmos dados para scripts. O comando só lê um arquivo local que o app atualiza a cada leitura: não abre o app, não usa a rede e não toca em credencial nenhuma.

## Provedores

| Provedor | Autenticação | Janelas de cota | Análise | Custo |
| --- | --- | --- | :-: | :-: |
| **Claude Code** | OAuth, ou importação em um clique do login do CLI | Sessão 5h + semanal (+ Opus semanal) | ✅ local | ✅ equivalente API |
| **Codex** | OAuth | Semanal + janelas por recurso (ex.: Spark) | ✅ conta | — |
| **GitHub Copilot** | **Zero-config** — lê o login do Copilot/gh CLI | Chat, autocomplete, premium | — | — |
| **Cursor** | **Zero-config** — lê a sessão local do Cursor; usa a sessão do Cursor CLI enquanto o IDE está fechado | Saldo + % do ciclo | ✅ conta | ✅ custo reportado |
| **GrokBot** | **Zero-config** — reutiliza a sessão do Cursor (IDE ou CLI) | Cota semanal separada do GrokBot | incluído no Cursor | — |
| **Antigravity** | **Zero-config** — lê o login do IDE Antigravity | Grupos Gemini e Claude/GPT, 5h + semanal | — | — |
| **Devin** | **Zero-config** — lê as credenciais locais do Devin | Janelas diária (quando exposta pelo plano) + semanal de ACU | ✅ local | — |
| **SuperGrok** | OAuth device code | Janela semanal | — | — |
| **OpenRouter** | Chave de API | Saldo de créditos | — | fonte da tabela |
| **MiniMax** | Chave de API (global ou China) | 5h + semanal, pior-modelo-vence | — | — |
| **OpenCode** | Chave de API + banco local | 5h / semanal / mensal (estimado) | ✅ local | ✅ |
| **MiMo** | Sessão web no app (auto-recuperável) ou estimativa manual | Plano mensal | — | — |
| **Kiro** | Importação explícita da sessão OIDC do Kiro CLI, isolada por conta; adota uma sessão nova do IDE/CLI do Kiro quando a guardada expira | Créditos mensais exatos + plano + renovação | — | — |
| **Kimi Code** | OAuth por device code no navegador, isolado por conta | 5h, janelas semanal/mensal + carteira de booster quando informada | — | — |
| **Kimi / Moonshot API** | Chave de API global | Saldo disponível em USD, separado do Kimi Code | — | — |
| **GLM / Z.ai Coding Plan** | Chave global do Coding Plan | Uso da cota de código/ferramentas; renovação só quando informada | — | — |
| **GLM / Z.ai API** | Chave de API global | Validação de acesso; saldo/gasto no portal do provedor | — | — |
| **Qwen / Model Studio** | Chave global do Coding Plan ou PAYG | Validação de acesso; cota consumida/gasto exigem login no Console | — | — |
| **DeepSeek API** | Chave de API | Saldo por moeda | — | — |
| **Mistral Organization** | Chave Admin do Backoffice | Gasto mensal e limite da organização (USD) | — | — |
| **Mistral API** | Chave de API padrão | Validação de acesso; o gasto exige a conexão Admin | — | — |
| **Meta Muse / Spark API** | Chave da Meta Model API | Validação de acesso; uso total/saldo no portal do provedor | — | — |

Adicione essas contas em **Preferências → Adicionar conta…**. Conexões novas por API validam a chave antes de salvar. Chaves e sessões OAuth ficam isoladas por ID de conta no Keychain; chaves/contas duplicadas não são cadastradas de novo. A validação de catálogo nunca produz uma cota sintética.

Para o Kiro, entre com `kiro-cli login` e escolha **Kiro → Importar do Kiro CLI**. Troque a conta do CLI e repita **Adicionar conta** para outra conta. O importador lê o banco do CLI uma vez e não o modifica. O registro OIDC expira mais ou menos a cada 90 dias; quando a cópia guardada não consegue mais renovar, o OkTally adota sozinho uma sessão válida do mesmo usuário e perfil no IDE ou no CLI do Kiro, ainda sem escrever nos arquivos do Kiro.

**Cursor e GrokBot com o IDE fechado.** Desde o Cursor 3.34 o IDE faz login por cerca de 25 horas de cada vez, e só o IDE aberto consegue renovar essa sessão. Para o Cursor e o GrokBot continuarem atualizando com o IDE fechado, rode `cursor-agent login` uma vez no Terminal. O OkTally passa a usar a sessão de 60 dias do próprio Cursor CLI — só quando ela é da mesma conta do IDE — e a renova no lugar antes de vencer, do mesmo jeito que o CLI faz (inclusive sessões presas a DPoP). A sessão do IDE nunca é tocada.

**Sessão MiMo auto-recuperável.** A sessão do console Xiaomi vive numa web view persistente dentro do app. Quando o cookie STS de curta duração expira, o OkTally recarrega o console e tenta de novo de forma transparente — você só loga de novo se o SSO da Xiaomi morrer de verdade.

**Tolerante a drift de schema.** São APIs em boa parte não documentadas. O OkTally decodifica só os campos que consome, trata como opcional o que o tráfego real já mostrou `null`, e mantém o **último dado bom** na tela (com "Atualizado há X") quando um poll falha.

## Como funciona

```mermaid
flowchart LR
    subgraph Providers["Plugins de provedor"]
        P1["Claude · Codex · Copilot · Cursor · GrokBot<br/>Antigravity · Devin · SuperGrok · OpenRouter<br/>MiniMax · OpenCode · MiMo"]
    end
    P1 -->|"ProviderSnapshot<br/>(QuotaShape)"| S[Scheduler]
    S --> DB[(Histórico SQLite<br/>30 dias completos, depois diário)]
    S --> AE[Motor de alertas<br/>edge-triggered]
    AE --> N[Notificações do macOS]
    DB --> FE[Previsão de pace em 24h<br/>semanal + mensal]
    FE --> UI["Barra de menu · Popover<br/>Visão geral · Análise"]
    S --> UI
    PE[Motor de preços<br/>tabela do OpenRouter] --> UI
```

Cada provedor é um plugin que implementa um único protocolo `UsageProvider` e normaliza seus dados num único modelo `QuotaShape` — janela deslizante, contador periódico, saldo de créditos, medido ou estimado — para a UI nunca precisar tratar um fornecedor como caso especial.

## Instalação

### DMG (recomendado)

Requer macOS 26 (Tahoe) ou mais recente. Versões anteriores do macOS não são mais suportadas e não recebem atualizações.

1. Baixe o `.dmg` da [versão mais recente](https://github.com/OkamiOps/OkTally/releases/latest).
2. Abra e arraste **OkTally** para Aplicativos.
3. Abra. O app é notarizado pela Apple, então o macOS só pede para confirmar que ele veio da internet. (Até a 0.13 ele bloqueia a primeira abertura: **Ajustes do Sistema → Privacidade e Segurança → Abrir Mesmo Assim**.)

A partir da 0.14 esta é a última instalação à mão: o OkTally [se atualiza sozinho](#atualizações).

### Compilar do código

Requer Xcode Command Line Tools com Swift 6.2 ou mais novo (o manifesto declara `swift-tools-version: 6.2`).

```bash
git clone https://github.com/OkamiOps/OkTally.git
cd OkTally
bash Scripts/build_app.sh    # gera .build/OkTally.app
```

Para empacotar como um DMG de arrastar-e-soltar: `bash Scripts/make_dmg.sh`.

> **Assinatura estável:** o `build_app.sh` assina automaticamente com uma identidade estável — o certificado autoassinado `OkTally Dev` se você criou um, senão qualquer certificado **Apple Development** já presente na máquina. Só quando nenhum dos dois existe ele cai para assinatura ad-hoc, que muda a identidade do app a cada build e força novo login nos provedores após cada rebuild.

## Atualizações

O OkTally procura uma versão nova de hora em hora, baixa em segundo plano e reinicia quando nenhuma janela dele está aberta. Depois, o menu conta o que mudou, e suas contas continuam conectadas. O arquivo e o feed precisam ter a assinatura do OkTally, ou nada é instalado.

**Preferências → Geral → Sistema** desliga isso ou verifica na hora. Desligado, um aviso no menu espera o seu clique.

## Primeiros passos

1. Clique no item do OkTally na barra de menu — o primeiro uso mostra a chamada **conecte seu primeiro provedor** e pergunta se é para abrir junto com o Mac.
2. Abra as **Preferências** e conecte cada provedor que você usa — login OAuth, chave de API, ou nada no caso de Cursor/GrokBot/Copilot/Devin.
3. Arraste as contas em **Preferências → Contas** na ordem que você quer.
4. De volta ao popover, fixe as janelas que importam com o ícone de alfinete.
5. Ajuste os limites de alerta (70/90/100% + saldo baixo) em **Preferências → Geral**.
6. Abra a **Visão geral** para o painel completo e a aba **Análise**.

## Desenvolvimento

```bash
swift test    # 1038 testes unitários
```

As releases saem de um Mac com o Developer ID do time, um perfil do `notarytool` e a chave do Sparkle no Keychain:

```bash
bash Scripts/release.sh 0.14.0-beta             # ensaio: testa, constrói, notariza e confere
bash Scripts/release.sh 0.14.0-beta --publish   # o mesmo, e publica
```

Publicar é atualizar: todo OkTally instalado lê o `appcast.xml` da release mais recente do GitHub e passa para ela em até uma hora. Uma release feita de outro jeito sai sem o feed, e ninguém se atualiza até a próxima.

| Diretório | O que mora lá |
| --- | --- |
| `Sources/OkTally/Core` | `QuotaShape`, scheduler, previsão de pace, alertas, histórico e análise — puros e testados |
| `Sources/OkTally/Plugins` | Uma pasta por provedor; cada uma normaliza em `ProviderSnapshot` |
| `Sources/OkTally/UI` | Popover, pace por cota, gráfico de previsão, visão geral, análise e paleta |
| `Sources/OkTally/Pricing` | Fonte da tabela de preços + motor de custos |
| `Sources/OkTally/Storage` | Histórico de snapshots GRDB/SQLite com retenção |
| `docs/superpowers/` | Documentos de design e notas de pesquisa |

## Privacidade

Tudo roda localmente no seu Mac.

- Tokens OAuth e chaves de API ficam no **Keychain do macOS**, nunca em texto puro.
- O histórico de uso vive em bancos **SQLite** locais: as leituras de cota completas por 30 dias e depois uma por dia, e o total diário de tokens até você remover a conta.
- O comando `oktally` lê um arquivo local (`~/Library/Application Support/OkTally/quotas.json`) com cotas e apelidos das contas, nunca credenciais nem e-mails inteiros.
- A análise de Claude Code / OpenCode lê arquivos **que já estão na sua máquina** — nada é enviado.
- A única credencial que o OkTally escreve fora dos próprios itens do Keychain é a **sessão do Cursor CLI**, renovada no lugar (nos itens do Keychain do CLI ou em `~/.cursor/auth.json`) para não vencer. Ela nunca é apagada e só é enviada ao Cursor.
- Sem telemetria, sem analytics, sem servidores nossos — o OkTally fala com as APIs dos próprios provedores, com a tabela pública de preços do OpenRouter e com o GitHub, para procurar versões novas.

## Roadmap

- [x] Badges de plano (Pro/Free/Business) nos cards
- [x] Atualização automática (assinada, em segundo plano)
- [x] Localização (inglês + português, o idioma do sistema ou a sua escolha)
- [x] Antigravity como provedor zero-config
- [x] Builds notarizadas
- [ ] Mais provedores zero-config (Gemini CLI, Qwen)

## Licença

[MIT](LICENSE) © OkamiOps
