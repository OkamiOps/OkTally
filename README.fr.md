<div align="center">

# OkTally

**Tous les quotas de vos abonnements IA dans la barre de menus macOS — avant de heurter le mur.**

[![Platform](https://img.shields.io/badge/plateforme-macOS%2026%2B-black?style=flat&logo=apple)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.9-F05138?style=flat&logo=swift&logoColor=white)](https://swift.org)
[![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF?style=flat)](https://developer.apple.com/xcode/swiftui/)
[![License](https://img.shields.io/badge/licence-MIT-blue?style=flat)](LICENSE)
[![Release](https://img.shields.io/github/v/release/OkamiOps/OkTally?include_prereleases&style=flat&color=orange)](https://github.com/OkamiOps/OkTally/releases)
[![Tests](https://img.shields.io/badge/tests-1038%20r%C3%A9ussis-brightgreen?style=flat)](#d%C3%A9veloppement)
[![No telemetry](https://img.shields.io/badge/t%C3%A9l%C3%A9m%C3%A9trie-aucune-success?style=flat)](#confidentialit%C3%A9)

[English](README.md) | [Deutsch](README.de.md) | **Français** | [Português (BR)](README.pt-BR.md)

<br />

<img src="docs/assets/menubar.png" width="260" alt="Barre de menus OkTally avec plusieurs fenêtres de quota épinglées" />

<br />
<br />

<img src="docs/assets/popover.png" width="410" alt="Popover OkTally avec une prévision détaillée et des barres de rythme compactes pour chaque quota renouvelable par fournisseur et modèle" />

<sub>Toutes les captures utilisent des données de démonstration.</sub>

</div>

---

## Pourquoi OkTally

Les outils IA par abonnement ne préviennent pas. La fenêtre de 5 heures de Claude Code se ferme en plein refactoring, le plafond hebdomadaire tombe un jeudi, et le premier signe est le message *« vous avez atteint votre limite »*. Pendant ce temps, le quota disponible sur un autre abonnement dort, parce que rien ne vous dit qu'il est là.

OkTally est une **app native de barre de menus macOS** qui garde tous ces quotas visibles d'un coup d'œil — une bande colorée dans la barre, un popover avec la vue complète, une fenêtre d'ensemble avec analyse d'usage, et une notification **avant** l'épuisement, pas après.

## Fonctionnalités en un coup d'œil

| | Fonctionnalité | Ce qu'elle fait |
| :-: | --- | --- |
| 📌 | **Un seul chiffre dans la barre** | Épinglez autant de fenêtres que voulu ; la barre affiche le symbole de la marque et la fenêtre la *plus tendue*, colorée seulement quand ça serre |
| ↕️ | **Ordre des comptes** | Glissez la liste Contas dans Préférences ; Vue d'ensemble, popover, encoche et Analyse suivent |
| 🕳️ | **Panneau dans l'encoche** | Sur l'écran intégré du MacBook, un panneau noir collé à l'encoche : petits traits au repos, quotas complets au survol, popover au clic |
| 🎯 | **Popover goulot-d'abord** | Le quota le plus risqué reçoit une prévision détaillée ; les lignes fournisseur/modèle gardent chacune leurs barres de rythme compactes |
| 📈 | **Prévisions de rythme sur 24h** | Les limites hebdomadaires et mensuelles comparent le rythme récent au renouvellement et indiquent s'il faut ralentir, maintenir ou accélérer |
| 🪟 | **Fenêtre Vue d'ensemble** | Sidebar, ligne de KPI (fournisseurs · goulot · coût estimé), barres capsules par fenêtre, tendances 7 jours |
| 📊 | **Onglet Analyse** | Statistiques de tokens + heatmap façon GitHub, agrégées sur Cursor, Devin, Codex, Claude Code et OpenCode — streaks, pic quotidien, aujourd'hui/hier/30 jours et coût connu |
| 🔔 | **Alertes configurables** | Avertissement jusqu'à un jour avant l'épuisement d'un quota, avec les comptes qui ont encore de la marge ; notifications macOS à 70/90/100 % (au choix) et seuil de solde bas en USD — une fois par franchissement |
| 🤖 | **Quotas pour vos agents** | La commande fournie `/Applications/OkTally.app/Contents/Helpers/oktally` indique à Claude Code, Codex et aux autres agents quel compte a encore de la marge. L'instruction à coller dans `CLAUDE.md` ou `AGENTS.md` se copie dans **Preferences → General → System** |
| 💰 | **Coût estimé** | Tokens locaux × table de prix publique d'OpenRouter → « coût est. (30j) » sur la carte |
| 🧲 | **Détection zéro-config** | Cursor, GrokBot, GitHub Copilot, Antigravity et Devin utilisent les connexions déjà présentes sur votre Mac |
| 🔐 | **Secrets dans le trousseau** | Tokens OAuth et clés d'API jamais en clair ; tout tourne en local |

## La fenêtre Vue d'ensemble

<div align="center">
<img src="docs/assets/overview.png" width="640" alt="Fenêtre Vue d'ensemble avec KPI et cartes goulot-d'abord" />
</div>

Ouvrez-la depuis le popover (« Visão geral »). La sidebar liste chaque fournisseur avec un point de statut en direct ; la zone principale commence par le goulot actuel et la santé de la flotte, puis transforme chaque fenêtre de quota en carte colorée selon la pression, groupée entre surveillance, confortables et soldes. En fenêtre large, cela devient une grille compacte de cartes plutôt qu'un long tableau.

## L'onglet Analyse

<div align="center">
<img src="docs/assets/analytics.png" width="560" alt="Onglet Analyse avec chips de statistiques et heatmap d'usage" />
</div>

| Source | D'où viennent les chiffres | Notes |
| --- | --- | --- |
| **Codex** | API de statistiques du compte (ChatGPT) | Vrais tokens lifetime, tâche la plus longue, streaks |
| **Claude Code** | Transcriptions locales (`~/.claude/projects`) | Cache incrémental par fichier — premier scan un peu long, ensuite <0,1s |
| **OpenCode** | Base de sessions locale | Tokens par jour, cache/reasoning inclus, plus le coût enregistré localement |
| **Cursor** | API du dashboard Cursor | Tokens quotidiens de la fenêtre détaillée récente (catégories GrokBot incluses) et coût d'usage du cycle |
| **Devin** | Métriques de génération du `sessions.db` local | Tokens input/output/cache mesurés sans double comptage du contexte |

L'onglet **Análise** somme toutes les sources de tokens dans une heatmap + chips (total, pic quotidien, streak actuel/record, aujourd'hui, hier, 30 jours), avec la ventilation par fournisseur en dessous. Les chiffres locaux et rapportés sont des faits mesurés lorsqu'ils existent ; l'équivalence API est marquée comme estimation — rien n'est présenté comme une facture d'abonnement.

Les pages de détail ne restent pas vides quand les tokens sont indisponibles. Si OkTally n'a que des snapshots de quota, il en dérive une tendance de consommation honnête en points de pourcentage à partir de l'historique enregistré sur la machine et l'affiche en heatmap sur huit semaines. Le quota n'est jamais converti en faux tokens.

## Fournisseurs

| Fournisseur | Auth | Fenêtres de quota | Analyse | Coût |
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

Ajoutez ces comptes via **Preferences → Add account…**. Les nouvelles connexions par API valident la clé avant de l'enregistrer. Clés et sessions OAuth sont isolées par identifiant de compte dans le trousseau ; une clé ou un compte en double n'est pas réinscrit. La validation du catalogue ne produit jamais de quota synthétique.

Pour Kiro, connectez-vous avec `kiro-cli login`, puis choisissez **Kiro → Import from Kiro CLI**. L'import lit la base du CLI une fois et ne la modifie pas. L'enregistrement OIDC expire environ tous les 90 jours ; quand la copie enregistrée ne peut plus se renouveler, OkTally adopte de lui-même une session valide du même utilisateur et du même profil depuis l'IDE ou le CLI Kiro, toujours sans écrire dans les fichiers de Kiro.

**Cursor et GrokBot avec l'IDE fermé.** Depuis Cursor 3.34, l'IDE vous connecte pour environ 25 heures à la fois, et seul l'IDE ouvert peut renouveler cette session. Pour que Cursor et GrokBot continuent à se mettre à jour IDE fermé, lancez une fois `cursor-agent login` dans le Terminal. OkTally bascule alors sur la session de 60 jours du Cursor CLI — seulement si elle appartient au même compte que l'IDE — et la renouvelle sur place avant son expiration, comme le fait le CLI lui-même (sessions liées à DPoP comprises). La session de l'IDE n'est jamais touchée.

**Tolérant au drift de schéma.** Des API majoritairement non documentées : OkTally ne décode que les champs consommés, les traite comme optionnels dès que le trafic réel a montré `null`, et conserve les **dernières bonnes données** à l'écran (« mis à jour il y a X ») quand un poll échoue.

## Installation

### DMG (recommandé)

Nécessite macOS 26 (Tahoe) ou ultérieur. Les versions antérieures de macOS ne sont plus prises en charge et ne recevront plus de mises à jour.

1. Téléchargez le `.dmg` de la [dernière version](https://github.com/OkamiOps/OkTally/releases/latest).
2. Ouvrez-le et glissez **OkTally** dans Applications.
3. Ouvrez-la. L'app est notariée par Apple, macOS demande seulement de confirmer qu'elle vient d'Internet. (Jusqu'à la 0.13, il bloque le premier lancement : **Réglages Système → Confidentialité et sécurité → Ouvrir quand même**.)

À partir de la 0.14, c'est la dernière installation à la main : OkTally cherche une nouvelle version toutes les heures, la télécharge en arrière-plan, vérifie la signature et redémarre dès qu'aucune de ses fenêtres n'est ouverte. Pour désactiver : **Preferences → General → System**.

### Compiler depuis les sources

Nécessite les Xcode Command Line Tools avec Swift 6.2+ (le manifeste déclare `swift-tools-version: 6.2`).

```bash
git clone https://github.com/OkamiOps/OkTally.git
cd OkTally
bash Scripts/build_app.sh    # construit .build/OkTally.app
```

> **Recommandé :** créez un certificat auto-signé nommé `OkTally Dev` (Trousseau d'accès → Assistant de certification), sinon les signatures ad-hoc invalident les ACL du trousseau à chaque build.

## Premiers pas

1. Cliquez sur OkTally dans la barre de menus — le premier lancement affiche l'appel **connectez votre premier fournisseur**.
2. Ouvrez les **Préférences** et connectez chaque fournisseur — OAuth, clé d'API, ou rien du tout (Cursor/GrokBot/Copilot/Devin).
3. Glissez les comptes dans **Préférences → Contas** dans l'ordre voulu.
4. Dans le popover, épinglez les fenêtres importantes avec l'icône d'épingle.
5. Réglez les seuils d'alerte (70/90/100 % + solde bas) dans **Préférences → Général**.
6. Ouvrez **Visão geral** pour le tableau de bord complet et l'onglet **Análise**.

## Développement

```bash
swift test    # 1038 tests unitaires
```

Chaque fournisseur est un plugin derrière un unique protocole `UsageProvider` et normalise ses données dans un modèle `QuotaShape`, si bien que l'UI n'a jamais à traiter un vendeur comme un cas particulier. Les documents de conception vivent dans `docs/superpowers/`.

## Confidentialité

Tout tourne en local sur votre Mac.

- Tokens OAuth et clés d'API dans le **trousseau macOS**, jamais en clair.
- Historique d'usage dans une base **SQLite** locale (quotas complets sur 30 jours, puis une valeur par jour ; totaux quotidiens de tokens conservés).
- L'analyse Claude Code / OpenCode lit des fichiers **déjà sur votre machine** — rien n'est envoyé.
- Le seul identifiant qu'OkTally écrit hors de ses propres entrées du trousseau est la **session du Cursor CLI**, renouvelée sur place (dans les entrées du trousseau du CLI ou dans `~/.cursor/auth.json`) pour qu'elle n'expire pas. Elle n'est jamais supprimée et n'est envoyée qu'à Cursor.
- Pas de télémétrie, pas d'analytics, pas de serveurs externes.

## Licence

[MIT](LICENSE) © OkamiOps
