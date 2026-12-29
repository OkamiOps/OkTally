<div align="center">

# OkTally

**Tous les quotas de vos abonnements IA dans la barre de menus macOS, avant de heurter le mur.**

[![Platform](https://img.shields.io/badge/plateforme-macOS%2026%2B-black?style=flat&logo=apple)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.9-F05138?style=flat&logo=swift&logoColor=white)](https://swift.org)
[![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF?style=flat)](https://developer.apple.com/xcode/swiftui/)
[![License](https://img.shields.io/badge/licence-MIT-blue?style=flat)](LICENSE)
[![Release](https://img.shields.io/github/v/release/OkamiOps/OkTally?include_prereleases&style=flat&color=orange)](https://github.com/OkamiOps/OkTally/releases)
[![Tests](https://img.shields.io/badge/tests-993%20r%C3%A9ussis-brightgreen?style=flat)](#d%C3%A9veloppement)
[![No telemetry](https://img.shields.io/badge/t%C3%A9l%C3%A9m%C3%A9trie-aucune-success?style=flat)](#confidentialit%C3%A9)

[English](README.md) | [Deutsch](README.de.md) | **Français** | [Português (BR)](README.pt-BR.md)

<br />

<img src="docs/assets/desktop.webp" alt="OkTally sur un Mac : l'île en haut de l'écran, l'élément de la barre de menus, le menu ouvert et la fenêtre avec une bande de couleur par compte" />

<sub>Toutes les images utilisent des données de démonstration. L'app parle anglais et portugais.</sub>

</div>

---

## Pourquoi OkTally

Les outils IA par abonnement ne préviennent pas. La fenêtre de 5 heures de Claude Code se ferme en plein refactoring, le plafond hebdomadaire tombe un jeudi, et le premier signe est le message *« vous avez atteint votre limite »*. Pendant ce temps, le quota disponible sur un autre abonnement dort, parce que rien ne vous dit qu'il est là.

OkTally est une **app native de barre de menus macOS** qui garde tous ces quotas sous les yeux : ce qu'il reste, quand il s'épuise à votre rythme et quand il se renouvelle. Elle prévient **avant** l'épuisement, pas après.

## Lire une bande

Chaque compte a sa couleur et sa bande, avec les prochains jours devant lui.

| Vous voyez | Cela veut dire |
| --- | --- |
| **Couleur forte** | Ce qui restera au moment du renouvellement |
| **Couleur pâle** | Ce que vous utiliserez encore d'ici là |
| **Rayures rouges** | Le temps que vous passerez sans quota |
| **Ligne pointillée** | La prévision, à votre rythme des dernières 24 heures |
| **Poteau blanc** | Le moment du renouvellement |

Faites glisser **now** pour voir n'importe quel moment à venir.

## Fonctionnalités en un coup d'œil

| | Fonctionnalité | Ce qu'elle fait |
| :-: | --- | --- |
| 🌅 | **Horizon** | Tous les comptes sur une frise de 3, 7 ou 30 jours. Cliquez sur l'un d'eux pour voir ce que vous utilisez par jour, ce que vous pouvez utiliser, quand il s'épuise et combien de temps vous seriez sans |
| 🏝️ | **Île** | Jusqu'à quatre comptes toujours visibles en haut de l'écran : autour de l'encoche du MacBook, flottants sur tout autre écran. En barres, en chiffres ou en ligne. Au survol, elle les montre tous |
| 📌 | **Élément de barre de menus** | Les comptes choisis, en chiffres ou en barres, ou simplement le plus tendu. L'heure n'apparaît que si le quota ne suffira pas |
| 📋 | **Menu** | À un clic : le graphique d'un compte et une colonne pour chacun, avec la session de 5 heures quand c'est elle qui vous freine |
| ↕️ | **Un seul ordre partout** | Faites glisser un compte sur l'île, dans le menu ou dans la fenêtre, et tout suit |
| 🎨 | **Une couleur qui a un sens** | À qui est le quota, dans une couleur que vous pouvez changer, ou ce qu'il reste, sur une échelle que vous définissez |
| 🔎 | **Une taille par écran** | Quatre tailles de texte, une pour l'écran du Mac et une autre pour le moniteur. La fenêtre, le menu et l'île suivent |
| 📊 | **Usage** | Tokens par jour de Claude Code, Codex, Cursor, Devin et OpenCode, un calendrier de l'année, vos plus gros jours et le prix au tarif API, conservés pour de bon |
| 🔔 | **Six alertes** | Ne tiendra pas jusqu'au renouvellement, presque épuisé, de retour, bientôt perdu, solde bas, session expirée. Chacune a son interrupteur, et un compte peut être mis en sourdine |
| 🤖 | **Quotas pour vos agents** | **Settings → Show quotas to agents** installe un petit skill pour Claude Code et Codex, qui vérifient alors ce qu'il reste avant de choisir un modèle. Rien à copier, `CLAUDE.md` et `AGENTS.md` ne sont pas touchés. Les autres agents et scripts lancent `/Applications/OkTally.app/Contents/Helpers/oktally` |
| 🧲 | **Rien à coller** | Les comptes déjà connectés sur votre Mac sont trouvés au premier lancement : Cursor, GrokBot, Claude Code, GitHub Copilot, Antigravity, Devin et OpenCode |
| 🔄 | **Se met à jour toute seule** | Télécharge en arrière-plan, vérifie la signature et redémarre quand vous ne l'utilisez pas |
| 🔐 | **Secrets dans le trousseau** | Tokens OAuth et clés d'API jamais en clair ; tout tourne en local |

## L'île et la barre de menus

<div align="center">
<img src="docs/assets/island.webp" width="720" alt="L'île ouverte : chaque compte avec ce qu'il reste, la session de 5 heures, le renouvellement et un cercle pour le mettre sur l'île" />
</div>

Survolez l'île et tous les comptes sont là. Cliquez sur un cercle pour mettre un compte sur l'île ou l'en retirer, et faites glisser une ligne pour changer l'ordre.

<div align="center">
<img src="docs/assets/surfaces.webp" width="820" alt="L'écran Island and bar : aperçu en direct, une carte par compte, puis le style, les écrans et la place de l'île" />
</div>

**Island and bar** a le reste, avec un aperçu en direct : quel quota de chaque compte montrer, le style, quand écrire l'heure d'épuisement, ouverture au survol ou au clic, sur quels écrans et à quel endroit.

## Consommation

<div align="center">
<img src="docs/assets/usage.webp" width="820" alt="L'écran Usage : tokens des 30 derniers jours par compte et par jour, un calendrier de l'année avec les cinq plus gros jours et le prix au tarif API" />
</div>

| Source | D'où viennent les chiffres | Notes |
| --- | --- | --- |
| **Codex** | API de statistiques du compte (ChatGPT) | Tokens par jour pour tout le compte |
| **Claude Code** | Transcriptions locales (`~/.claude/projects`) | Chaque fichier est lu une fois ; la répartition par modèle et cache donne le prix au tarif API |
| **OpenCode** | Base de sessions locale | Tokens par jour, cache/reasoning inclus, plus le coût enregistré localement |
| **Cursor** | API du dashboard Cursor | Tokens par jour (GrokBot inclus) et coût d'usage du cycle |
| **Devin** | Métriques de génération du `sessions.db` local | Tokens input, output et cache mesurés, sans compter le contexte deux fois |

Dans le calendrier, la couleur dit quel compte vous avez le plus utilisé ce jour-là et son intensité dit combien ; vos cinq plus gros jours sont numérotés. Les coûts sont le prix des mêmes tokens au tarif API, jamais une facture d'abonnement. Les comptes qui ne donnent qu'un quota sont nommés comme tels : OkTally n'invente pas de tokens à partir de pourcentages.

Les totaux du jour sont enregistrés à chaque lecture et jamais jetés. Le calendrier garde donc les jours qu'une source a oubliés : Claude Code supprime les conversations de terminal après 30 jours par défaut, et Cursor ne répond que pour les 35 derniers.

## Fournisseurs

| Fournisseur | Connexion | Quotas | Tokens | Coût |
| --- | --- | --- | :-: | :-: |
| **Claude Code** | OAuth, ou import en un clic de la session CLI | Session 5h + hebdo (+ Opus) | ✅ local | ✅ équivalent API |
| **Codex** | OAuth | Hebdo + fenêtres par fonctionnalité (ex. Spark) | ✅ compte | — |
| **GitHub Copilot** | **Zéro-config** — lit la session Copilot/gh CLI | Chat, complétions, premium | — | — |
| **Cursor** | **Zéro-config** — lit la session locale de Cursor ; utilise la session du Cursor CLI tant que l'IDE est fermé | Solde + % du cycle | ✅ compte | ✅ coût d'usage rapporté |
| **GrokBot** | **Zéro-config** — réutilise la session Cursor (IDE ou CLI) | Quota hebdomadaire GrokBot séparé | inclus dans Cursor | — |
| **Antigravity** | **Zéro-config** — lit la session de l'IDE Antigravity | Groupes Gemini et Claude/GPT, 5h + hebdo | — | — |
| **Devin** | **Zéro-config** — lit les identifiants Devin locaux | Fenêtres quotidienne (si exposée par le plan) + ACU hebdo | ✅ local | — |
| **SuperGrok** | OAuth device code | Fenêtre hebdo | — | — |
| **OpenRouter** | Clé d'API | Solde de crédits | — | source des prix |
| **MiniMax** | Clé d'API (globale ou Chine) | 5h + hebdo | — | — |
| **OpenCode** | Clé d'API + base locale | 5h / hebdo / mensuel (estimé) | ✅ local | ✅ |
| **MiMo** | Session web intégrée (auto-récupérable) ou saisie manuelle | Plan mensuel | — | — |
| **Kiro** | Import explicite de la session OIDC du Kiro CLI, isolée par compte ; adopte une session neuve de l'IDE/CLI Kiro quand celle enregistrée expire | Crédits mensuels exacts + plan + renouvellement | — | — |
| **Kimi Code** | OAuth par device code dans le navigateur, isolé par compte | 5h, fenêtres hebdo/mensuelles + portefeuille booster s'il est fourni | — | — |
| **Kimi / Moonshot API** | Clé d'API globale | Solde disponible en USD, séparé de Kimi Code | — | — |
| **GLM / Z.ai Coding Plan** | Clé globale du Coding Plan | Usage du quota code/outils ; renouvellement seulement s'il est fourni | — | — |
| **GLM / Z.ai API** | Clé d'API globale | Validation d'accès ; solde/dépenses dans le portail du fournisseur | — | — |
| **Qwen / Model Studio** | Clé globale Coding Plan ou PAYG | Validation d'accès ; quota consommé/dépenses exigent la Console | — | — |
| **DeepSeek API** | Clé d'API | Solde par devise | — | — |
| **Mistral Organization** | Clé d'API Admin du Backoffice | Dépenses mensuelles et limite de l'organisation (USD) | — | — |
| **Mistral API** | Clé d'API standard | Validation d'accès ; les dépenses exigent la connexion Admin | — | — |
| **Meta Muse / Spark API** | Clé Meta Model API | Validation d'accès ; usage total/solde dans le portail du fournisseur | — | — |
| **ElevenLabs** | Clé d'API (les clés restreintes nécessitent User → Read) | Crédits du forfait + renouvellement | — | — |
| **Higgsfield** | OAuth dans le navigateur, sur le serveur MCP officiel | Crédits mensuels du forfait + renouvellement, d'après le solde et la dernière recharge | — | — |
| **Alibaba Cloud** | AccessKey RAM (`bss:DescribeCoupons`), site international | Coupons de crédit : part restante, solde et expiration | — | — |
| **API compatible** | URL de base + clé de tout service compatible OpenAI ou Anthropic | Dépenses et limite si la passerelle les indique (LiteLLM, One API / New API) ; sinon, validation de l'accès | — | — |

Ajoutez-les dans **Accounts → Add account** : collez une clé et OkTally dit à qui elle est, ou choisissez un nom. La clé est testée avant d'être enregistrée. Clés et sessions OAuth sont isolées par identifiant de compte dans le trousseau ; une clé ou un compte en double n'est pas réinscrit. La validation du catalogue ne produit jamais de quota synthétique.

Pour Kiro, connectez-vous avec `kiro-cli login`, puis choisissez **Add account → Kiro → Bring from the Kiro CLI**. L'import lit la base du CLI une fois et ne la modifie pas. L'enregistrement OIDC expire environ tous les 90 jours ; quand la copie enregistrée ne peut plus se renouveler, OkTally adopte de lui-même une session valide du même utilisateur et du même profil depuis l'IDE ou le CLI Kiro, toujours sans écrire dans les fichiers de Kiro.

**Cursor et GrokBot avec l'IDE fermé.** Depuis Cursor 3.34, l'IDE vous connecte pour environ 25 heures à la fois, et seul l'IDE ouvert peut renouveler cette session. Pour que Cursor et GrokBot continuent à se mettre à jour IDE fermé, lancez une fois `cursor-agent login` dans le Terminal. OkTally bascule alors sur la session de 60 jours du Cursor CLI — seulement si elle appartient au même compte que l'IDE — et la renouvelle sur place avant son expiration, comme le fait le CLI lui-même (sessions liées à DPoP comprises). La session de l'IDE n'est jamais touchée.

**Tolérant au drift de schéma.** Des API majoritairement non documentées : OkTally ne décode que les champs consommés, les traite comme optionnels dès que le trafic réel a montré `null`, et garde la **dernière bonne lecture** à l'écran, avec son âge, quand une nouvelle échoue.

## Installation

### DMG (recommandé)

Nécessite un Mac avec puce Apple (M1 ou plus récente) et macOS 26 (Tahoe) ou ultérieur. Les versions antérieures de macOS ne sont plus prises en charge et ne recevront plus de mises à jour.

1. Téléchargez le `.dmg` de la [dernière version](https://github.com/OkamiOps/OkTally/releases/latest).
2. Ouvrez-le et glissez **OkTally** dans Applications.
3. Ouvrez-la. L'app est notariée par Apple, macOS demande seulement de confirmer qu'elle vient d'Internet. (Jusqu'à la 0.13, il bloque le premier lancement : **Réglages Système → Confidentialité et sécurité → Ouvrir quand même**.)

À partir de la 0.14, c'est la dernière installation à la main : OkTally cherche une nouvelle version à l'ouverture et toutes les 10 minutes, la télécharge en arrière-plan, vérifie la signature et redémarre dès qu'aucune de ses fenêtres n'est ouverte. Pour désactiver : **Settings → Update automatically**.

### Compiler depuis les sources

Nécessite les Xcode Command Line Tools avec Swift 6.2+ (le manifeste déclare `swift-tools-version: 6.2`).

```bash
git clone https://github.com/OkamiOps/OkTally.git
cd OkTally
bash Scripts/build_app.sh    # construit .build/OkTally.app
```

> **Recommandé :** créez un certificat auto-signé nommé `OkTally Dev` (Trousseau d'accès → Assistant de certification), sinon les signatures ad-hoc invalident les ACL du trousseau à chaque build.

## Premiers pas

1. Cliquez sur OkTally dans la barre de menus. Il liste les comptes déjà connectés sur votre Mac : un clic les relie.
2. Ajoutez les autres dans **Accounts → Add account**, par le navigateur ou avec une clé d'API.
3. Faites glisser les comptes dans votre ordre, partout où ils apparaissent.
4. Choisissez ce qui reste visible dans **Island and bar**.
5. Choisissez les alertes dans **Settings**, et faites glisser les deux repères qui disent ce que « peu » veut dire.

## Développement

```bash
swift test    # 993 tests unitaires
```

Chaque fournisseur est un plugin derrière un unique protocole `UsageProvider` et normalise ses données dans un modèle `QuotaShape`, si bien que l'UI n'a jamais à traiter un vendeur comme un cas particulier. Les documents de conception vivent dans `docs/superpowers/`.

## Confidentialité

Tout tourne en local sur votre Mac.

- Tokens OAuth et clés d'API dans le **trousseau macOS**, jamais en clair.
- Historique d'usage dans une base **SQLite** locale (quotas complets sur 30 jours, puis une valeur par jour ; totaux quotidiens de tokens conservés).
- Avec **Show quotas to agents**, OkTally écrit un fichier de skill pour Claude Code et un pour Codex. Désactiver les supprime.
- Les tokens de Claude Code, OpenCode et Devin sont lus dans des fichiers **déjà sur votre machine**. Rien n'est envoyé.
- Le seul identifiant qu'OkTally écrit hors de ses propres entrées du trousseau est la **session du Cursor CLI**, renouvelée sur place (dans les entrées du trousseau du CLI ou dans `~/.cursor/auth.json`) pour qu'elle n'expire pas. Elle n'est jamais supprimée et n'est envoyée qu'à Cursor.
- Pas de télémétrie, pas d'analytics, pas de serveurs externes.

## Licence

[MIT](LICENSE) © OkamiOps

Les logos des fournisseurs viennent de [lobe-icons](https://github.com/lobehub/lobe-icons) (MIT). Les marques appartiennent à leurs propriétaires et ne sont là que pour dire à qui est le quota. Les licences de tout ce qui est livré avec OkTally sont dans [THIRD_PARTY_LICENSES.txt](THIRD_PARTY_LICENSES.txt).
