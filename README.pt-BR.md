<div align="center">

# OkTally

**Todas as cotas das suas assinaturas de IA na barra de menu do macOS, antes de bater no limite.**

[![Platform](https://img.shields.io/badge/plataforma-macOS%2026%2B-black?style=flat&logo=apple)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.9-F05138?style=flat&logo=swift&logoColor=white)](https://swift.org)
[![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF?style=flat)](https://developer.apple.com/xcode/swiftui/)
[![License](https://img.shields.io/badge/licen%C3%A7a-MIT-blue?style=flat)](LICENSE)
[![Release](https://img.shields.io/github/v/release/OkamiOps/OkTally?include_prereleases&style=flat&color=orange)](https://github.com/OkamiOps/OkTally/releases)
[![Tests](https://img.shields.io/badge/testes-1000%20passando-brightgreen?style=flat)](#desenvolvimento)
[![No telemetry](https://img.shields.io/badge/telemetria-nenhuma-success?style=flat)](#privacidade)

[English](README.md) | [Deutsch](README.de.md) | [Français](README.fr.md) | **Português (BR)**

<br />

<img src="docs/assets/pt/desktop.webp" alt="O OkTally num Mac: a ilha no topo da tela, o item na barra de menu, o menu aberto e a janela com uma faixa colorida para cada conta" />

<sub>Todas as imagens usam dados de demonstração.</sub>

</div>

---

## Por que o OkTally

Ferramentas de IA por assinatura não avisam. A janela de 5 horas do Claude Code fecha no meio de um refactor, o teto semanal cai numa quinta-feira, e o primeiro sinal de problema é a mensagem *"você atingiu seu limite"*. Enquanto isso, a cota que você **tem** em outra assinatura fica parada, porque nada te mostra que ela existe.

O OkTally é um app **nativo de barra de menu do macOS** que deixa todas à vista: quanto resta, quando acaba no seu ritmo e quando renova. Ele avisa **antes** de acabar, não depois.

## Como ler uma faixa

Cada conta tem a sua cor e a sua faixa, com os próximos dias desenhados à frente.

| Você vê | Quer dizer |
| --- | --- |
| **Cor forte** | O que vai sobrar quando a cota renovar |
| **Cor fraca** | O que você ainda vai usar até lá |
| **Listras vermelhas** | O tempo que você vai ficar sem cota |
| **Linha tracejada** | A previsão, no seu ritmo das últimas 24 horas |
| **Poste branco** | Quando renova |

Arraste o **agora** para ver qualquer momento à frente.

## Recursos num relance

| | Recurso | O que faz |
| :-: | --- | --- |
| 🌅 | **Horizonte** | Todas as contas numa linha do tempo de 3, 7 ou 30 dias. Clique numa para ver quanto você gasta por dia, quanto dá para gastar, quando acaba e quanto tempo ficaria sem |
| 🏝️ | **Ilha** | Até quatro contas sempre à vista no topo da tela: em volta do notch do MacBook, ou flutuando em qualquer outro monitor. Em barras, números ou linha. Passe o mouse para ver todas |
| 📌 | **Item na barra de menu** | As contas que você escolher, em números ou barras, ou só quem estiver pior. A hora em que acaba só aparece quando vai faltar |
| 📋 | **Menu** | A um clique: o gráfico de uma conta e uma coluna para cada, com a sessão de 5 horas quando é ela que te segura |
| ↕️ | **Uma ordem só** | Arraste uma conta na ilha, no menu ou na janela, e todos os lugares acompanham. Ou ordene por quem acaba, renova ou tem menos |
| 🎨 | **Cor que diz alguma coisa** | De quem é a cota, numa cor que você pode trocar, ou quanto resta, numa escala que você define |
| 🔎 | **Um tamanho para cada tela** | Quatro tamanhos de texto, um para a tela do Mac e outro para o monitor. A janela, o menu e a ilha acompanham |
| 📊 | **Consumo** | Tokens por dia do Claude Code, Codex, Cursor, Devin e OpenCode, um calendário do ano, seus maiores dias e quanto custaria a preço de API, guardados para sempre |
| 🔔 | **Seis avisos** | Não chega até renovar, resta pouco, voltou, vai sobrar sem uso, saldo baixo, login caiu. Cada um tem a sua chave, e dá para calar uma conta só |
| 🤖 | **Cotas para os seus agentes** | Uma chave, e o Claude Code e o Codex conferem quanto resta antes de escolher um modelo ([veja abaixo](#para-agentes-de-ia)) |
| 🧲 | **Nada para colar** | As contas já logadas no seu Mac são achadas no primeiro uso: Cursor, GrokBot, Claude Code, GitHub Copilot, Antigravity, Devin e OpenCode |
| 🔄 | **Atualiza sozinho** | Baixa em segundo plano, confere a assinatura e reinicia quando você não está usando |
| 🔐 | **Segredos só no Keychain** | Tokens OAuth e chaves de API nunca ficam em texto puro, e tudo roda no seu Mac |

## A ilha e a barra de menu

<div align="center">
<img src="docs/assets/pt/island.webp" width="720" alt="A ilha aberta: todas as contas com quanto resta, a sessão de 5 horas, quando renova e um círculo para pôr na ilha" />
</div>

Passe o mouse na ilha e todas as contas estão lá. Clique num círculo para pôr ou tirar uma da ilha, e arraste uma linha para mudar a ordem.

<div align="center">
<img src="docs/assets/pt/surfaces.webp" width="820" alt="A tela Ilha e barra: a prévia ao vivo, um cartão por conta, e o formato, as telas e o lugar da ilha" />
</div>

**Ilha e barra** tem o resto, com uma prévia ao vivo: qual cota de cada conta mostrar, o formato, quando escrever a hora em que acaba, se abre com o mouse ou com um clique, em quais telas, e em que lugar.

## Consumo

<div align="center">
<img src="docs/assets/pt/usage.webp" width="820" alt="A tela Consumo: tokens dos últimos 30 dias por conta e por dia, um calendário do ano com os cinco maiores dias, e o custo a preço de API" />
</div>

*Quanto eu realmente uso, e em que dias?* Todas as fontes que contam tokens estão lá:

| Fonte | De onde vêm os números | Observações |
| --- | --- | --- |
| **Codex** | API de estatísticas da conta (ChatGPT) | Tokens por dia da conta inteira |
| **Claude Code** | Transcritos locais (`~/.claude/projects`) | Cada arquivo é lido uma vez; a divisão por modelo e cache dá o custo a preço de API |
| **OpenCode** | Banco local de sessões | Tokens por dia, com cache e raciocínio, mais o custo que o OpenCode registrou |
| **Cursor** | API de dashboard do Cursor | Tokens por dia (com o GrokBot) e o custo de uso do ciclo |
| **Devin** | Métricas de geração do `sessions.db` local | Tokens medidos de entrada, saída e cache, sem contar o contexto duas vezes |

No calendário, a cor diz qual conta você mais usou naquele dia e a força dela diz quanto, com os seus cinco maiores dias numerados. O custo é quanto os mesmos tokens sairiam a preço de API, nunca a fatura da sua assinatura. Contas que só informam cota aparecem ditas assim: o OkTally não inventa tokens a partir de porcentagens.

Os totais do dia são salvos a cada leitura e nunca descartados, então o calendário mantém os dias que a fonte já esqueceu: o Claude Code apaga conversas de terminal após 30 dias por padrão, e o Cursor só responde pelos últimos 35.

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

**Ajustes → Mostrar as cotas aos agentes** é tudo o que o Claude Code e o Codex precisam: instala uma skill pequena (`~/.claude/skills/oktally` e `~/.agents/skills/oktally`) que diz a eles para conferir isto antes de delegar trabalho ou escolher um modelo. Não há nada para copiar, o seu `CLAUDE.md` e o seu `AGENTS.md` ficam como estão, e desligar remove a skill.

Qualquer outro agente ou script pode rodar o comando direto, e `--json` imprime os mesmos dados para scripts. Ele só lê um arquivo local que o app atualiza a cada leitura: não abre o app, não usa a rede e não toca em credencial nenhuma.

## Provedores

| Provedor | Login | Cotas | Tokens | Custo |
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
| **ElevenLabs** | Chave de API (chaves restritas precisam de User → Read) | Créditos do plano + renovação | — | — |
| **Higgsfield** | OAuth no navegador, no servidor MCP oficial | Créditos mensais do plano + renovação, pelo saldo e pela última recarga | — | — |
| **Alibaba Cloud** | AccessKey de um usuário RAM (`bss:DescribeCoupon`), site internacional | Cupons de crédito: quanto resta, saldo e vencimento | — | — |
| **API compatível** | Endereço + chave de qualquer serviço compatível com OpenAI ou Anthropic | Gasto e limite quando o gateway informa (LiteLLM, One API / New API); nos outros, validação do acesso | — | — |

Adicione em **Contas → Adicionar conta**: cole uma chave e o OkTally diz de quem ela é, ou escolha um nome. A chave é testada antes de ser guardada. Chaves e sessões OAuth ficam isoladas por ID de conta no Keychain; chaves/contas duplicadas não são cadastradas de novo. A validação de catálogo nunca produz uma cota sintética. Toda conta pode ser removida, e remover uma que é lida de outro programa não mexe no seu login lá.

Para o Kiro, entre com `kiro-cli login` e escolha **Adicionar conta → Kiro → Trazer do Kiro CLI**. Para outra conta, troque a conta do CLI e faça o mesmo. O importador lê o banco do CLI uma vez e não o modifica. O registro OIDC expira mais ou menos a cada 90 dias; quando a cópia guardada não consegue mais renovar, o OkTally adota sozinho uma sessão válida do mesmo usuário e perfil no IDE ou no CLI do Kiro, ainda sem escrever nos arquivos do Kiro.

**Cursor e GrokBot com o IDE fechado.** Desde o Cursor 3.34 o IDE faz login por cerca de 25 horas de cada vez, e só o IDE aberto consegue renovar essa sessão. Para o Cursor e o GrokBot continuarem atualizando com o IDE fechado, rode `cursor-agent login` uma vez no Terminal. O OkTally passa a usar a sessão de 60 dias do próprio Cursor CLI — só quando ela é da mesma conta do IDE — e a renova no lugar antes de vencer, do mesmo jeito que o CLI faz (inclusive sessões presas a DPoP). A sessão do IDE nunca é tocada.

**Sessão MiMo auto-recuperável.** A sessão do console Xiaomi vive numa web view persistente dentro do app. Quando o cookie STS de curta duração expira, o OkTally recarrega o console e tenta de novo de forma transparente — você só loga de novo se o SSO da Xiaomi morrer de verdade.

**Tolerante a drift de schema.** São APIs em boa parte não documentadas. O OkTally decodifica só os campos que consome, trata como opcional o que o tráfego real já mostrou `null`, e mantém a **última leitura boa** na tela, com a idade dela, quando uma nova falha.

## Como funciona

```mermaid
flowchart LR
    subgraph Providers["Plugins de provedor"]
        P1["Claude · Codex · Copilot · Cursor · GrokBot<br/>Antigravity · Devin · SuperGrok · OpenRouter<br/>MiniMax · OpenCode · MiMo"]
    end
    P1 -->|"ProviderSnapshot<br/>(QuotaShape)"| S[Scheduler]
    S --> DB[(Histórico SQLite<br/>30 dias completos, depois diário)]
    S --> AE[Motor de alertas<br/>edge-triggered]
    AE --> N[Ilha e notificações<br/>do macOS]
    DB --> FE[Previsão de ritmo<br/>últimas 24 h, ou o seu dia comum]
    FE --> UI["Ilha · Barra de menu · Menu<br/>Janela"]
    S --> UI
    S --> CLI[comando oktally<br/>agentes e scripts]
    PE[Motor de preços<br/>tabela do OpenRouter] --> UI
```

Cada provedor é um plugin que implementa um único protocolo `UsageProvider` e normaliza seus dados num único modelo `QuotaShape` — janela deslizante, contador periódico, saldo de créditos, medido ou estimado — para a UI nunca precisar tratar um fornecedor como caso especial.

A previsão usa o que você gastou nas últimas 24 horas. Nas horas em que o Mac esteve desligado, e logo depois de renovar, usa o seu dia médio do último ciclo inteiro, então uma noite parada não vira "sobram 100%".

## Instalação

### DMG (recomendado)

Requer um Mac com chip Apple (M1 ou mais novo) e macOS 26 (Tahoe) ou mais recente. Versões anteriores do macOS não são mais suportadas e não recebem atualizações.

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

O OkTally é avisado na hora em que sai uma versão nova (o GitHub avisa um servidor pequeno, `Server/updates`, que avisa cada OkTally aberto; nada sobre o seu Mac é enviado), baixa em segundo plano e reinicia quando nenhuma janela dele está aberta. Depois, o menu conta o que mudou, e suas contas continuam conectadas. O arquivo e o feed precisam ter a assinatura do OkTally, ou nada é instalado.

**Ajustes → Atualizar sozinho** desliga isso, e **Verificar agora** fica logo abaixo. Desligado, um botão no menu espera o seu clique.

## Primeiros passos

1. Clique no OkTally na barra de menu. Ele lista as contas já logadas no seu Mac: um clique liga todas.
2. Adicione as outras em **Contas → Adicionar conta**, pelo navegador ou com uma chave de API.
3. Arraste as contas para a sua ordem, onde quer que elas apareçam.
4. Escolha o que fica à vista em **Ilha e barra**.
5. Escolha os avisos em **Ajustes**, e arraste os dois cortes que dizem quanto é "pouco".

## Desenvolvimento

```bash
swift test                        # 1000 testes unitários
bash Scripts/readme_images.sh     # desenha as imagens acima de novo
```

As releases saem de um Mac com o Developer ID do time, um perfil do `notarytool` e a chave do Sparkle no Keychain:

```bash
bash Scripts/release.sh 0.16.0-beta             # ensaio: testa, constrói, notariza e confere
bash Scripts/release.sh 0.16.0-beta --publish   # o mesmo, e publica
```

Num Mac sem ninguém na tela, `~/.config/oktally-release/env` pode apontar os scripts para um keychain separado e um arquivo de chave, e nada fica esperando um diálogo. `Scripts/release.sh` lista as variáveis.

Publicar é atualizar: todo OkTally instalado lê o `appcast.xml` da release mais recente do GitHub e passa para ela em até uma hora. Uma release feita de outro jeito sai sem o feed, e ninguém se atualiza até a próxima.

| Diretório | O que mora lá |
| --- | --- |
| `Sources/OkTally/Core` | `QuotaShape`, scheduler, previsão, alertas, as frases e datas que o app escreve: puros e testados |
| `Sources/OkTally/Plugins` | Uma pasta por provedor; cada uma normaliza em `ProviderSnapshot` |
| `Sources/OkTally/App` | O que as telas leem: contas, faixas, aparência, atualizações |
| `Sources/OkTally/UI` | A janela, o menu, a ilha, o item da barra, e as peças com que são desenhados |
| `Sources/OkTally/Auth` | Os logins e o Keychain |
| `Sources/OkTally/Notifications` | Quais avisos dar, e onde eles aparecem |
| `Sources/OkTally/Pricing` | Fonte da tabela de preços e motor de custos |
| `Sources/OkTally/Storage` | Leituras de cota e totais de tokens por dia, em GRDB/SQLite |
| `Sources/OkTallyQuotas` | O comando `oktally` |
| `docs/superpowers/` | Documentos de design e notas de pesquisa |

## Privacidade

Tudo roda localmente no seu Mac.

- Tokens OAuth e chaves de API ficam no **Keychain do macOS**, nunca em texto puro.
- O histórico de uso vive em bancos **SQLite** locais: as leituras de cota completas por 30 dias e depois uma por dia, e o total diário de tokens até você remover a conta.
- O comando `oktally` lê um arquivo local (`~/Library/Application Support/OkTally/quotas.json`) com cotas e apelidos das contas, nunca credenciais nem e-mails inteiros.
- Com **Mostrar as cotas aos agentes** ligado, o OkTally grava um arquivo de skill para o Claude Code e um para o Codex. Desligar apaga os dois.
- Os tokens do Claude Code, do OpenCode e do Devin são lidos de arquivos **que já estão na sua máquina**. Nada é enviado.
- A única credencial que o OkTally escreve fora dos próprios itens do Keychain é a **sessão do Cursor CLI**, renovada no lugar (nos itens do Keychain do CLI ou em `~/.cursor/auth.json`) para não vencer. Ela nunca é apagada e só é enviada ao Cursor.
- Sem telemetria, sem analytics, sem servidores nossos — o OkTally fala com as APIs dos próprios provedores, com a tabela pública de preços do OpenRouter e com o GitHub, para procurar versões novas.

## Roadmap

- [x] Visual novo: uma faixa por conta, uma ordem só, ilha em qualquer monitor
- [x] Atualização automática (assinada, em segundo plano)
- [x] Localização (inglês + português, o idioma do sistema ou a sua escolha)
- [x] Antigravity como provedor zero-config
- [x] Builds notarizadas
- [ ] Mais provedores zero-config (Gemini CLI, Qwen)

## Licença

[MIT](LICENSE) © OkamiOps

Os logos dos provedores vêm do [lobe-icons](https://github.com/lobehub/lobe-icons) (MIT). As marcas são de seus donos e estão aqui só para dizer de quem é cada cota. As licenças de tudo o que vai junto com o OkTally estão em [THIRD_PARTY_LICENSES.txt](THIRD_PARTY_LICENSES.txt).
