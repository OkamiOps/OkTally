<div align="center">

# OkTally

**Every AI coding subscription quota, in your macOS menu bar, before you hit the wall.**

[![Platform](https://img.shields.io/badge/platform-macOS%2026%2B-black?style=flat&logo=apple)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.9-F05138?style=flat&logo=swift&logoColor=white)](https://swift.org)
[![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF?style=flat)](https://developer.apple.com/xcode/swiftui/)
[![License](https://img.shields.io/badge/license-MIT-blue?style=flat)](LICENSE)
[![Release](https://img.shields.io/github/v/release/OkamiOps/OkTally?include_prereleases&style=flat&color=orange)](https://github.com/OkamiOps/OkTally/releases)
[![Tests](https://img.shields.io/badge/tests-1000%20passing-brightgreen?style=flat)](#development)
[![No telemetry](https://img.shields.io/badge/telemetry-none-success?style=flat)](#privacy)

**English** | [Deutsch](README.de.md) | [Français](README.fr.md) | [Português (BR)](README.pt-BR.md)

<br />

<img src="docs/assets/desktop.webp" alt="OkTally on a Mac: the island at the top of the screen, the item in the menu bar, the open menu, and the window with one colored lane per account" />

<sub>All images use demo data.</sub>

</div>

---

## Why OkTally

Subscription AI tools don't warn you. Claude Code's 5-hour window closes mid-refactor, the weekly cap lands on a Thursday, and the first sign of trouble is a *"you've reached your limit"* message. Meanwhile the quota you *do* have sitting on another subscription goes unused, because nothing tells you it's there.

OkTally is a **native macOS menu bar app** that keeps all of them in sight: how much is left, when it runs out at your pace, and when it renews. It warns you **before** you run out instead of after.

## Reading a lane

Every account has its own color and its own lane, with the next days laid out ahead of it.

| You see | It means |
| --- | --- |
| **Strong color** | What will be left over when the quota renews |
| **Weak color** | What you will still use until then |
| **Red stripes** | How long you will be without quota |
| **Dashed line** | The forecast, at your pace over the last 24 hours |
| **White pole** | When it renews |

Drag the **now** handle to see any moment ahead.

## Features at a glance

| | Feature | What it does |
| :-: | --- | --- |
| 🌅 | **Horizon** | Every account on one timeline of 3, 7 or 30 days. Click one to see how much you use a day, how much you can use, when it runs out and for how long you would be without it |
| 🏝️ | **Island** | Up to four accounts always in sight at the top of the screen: around the notch of a MacBook, floating on any other display. As bars, numbers or a line. Hover it for all of them |
| 📌 | **Menu bar item** | The accounts you pick, as numbers or bars, or simply whoever is worst off. The time it runs out appears only when it won't last |
| 📋 | **Menu** | One click away: the chart of one account and a column for each, with its 5-hour session when that is what holds you back |
| ↕️ | **One order everywhere** | Drag an account on the island, in the menu or in the window and every place follows. Or sort by what ends, renews or has least left |
| 🎨 | **Color that says something** | Whose quota it is, in a color you can change, or how much is left, on a scale you define |
| 🔎 | **A size for each screen** | Four text sizes, one choice for the Mac's own screen and another for your monitor. The window, the menu and the island follow it |
| 📊 | **Usage** | Tokens per day for Claude Code, Codex, Cursor, Devin and OpenCode, a calendar of the year, your biggest days and what it would cost at API prices, kept for good |
| 🔔 | **Six warnings** | Won't last until it renews, little left, back again, about to go unused, low balance, signed out. Each has its own switch, and you can silence a single account |
| 🤖 | **Quotas for your agents** | One switch and Claude Code and Codex check what is left before picking a model ([see below](#for-ai-agents)) |
| 🧲 | **Nothing to paste** | Accounts already signed in on your Mac are found on the first launch: Cursor, GrokBot, Claude Code, GitHub Copilot, Antigravity, Devin and OpenCode |
| 🔄 | **Updates itself** | Downloads in the background, checks the signature and restarts when you are not using it |
| 🔐 | **Secrets stay in the Keychain** | OAuth tokens and API keys never touch plaintext, and everything runs on your Mac |

## The island and the menu bar

<div align="center">
<img src="docs/assets/island.webp" width="720" alt="The open island: every account with how much is left, the 5-hour session, when it renews and a circle to put it on the island" />
</div>

Hover the island and every account is there. Click a circle to put it on the island or take it off, and drag a row to change the order.

<div align="center">
<img src="docs/assets/surfaces.webp" width="820" alt="The Island and bar screen: a live preview, a card per account, and the style, screens and place of the island" />
</div>

**Island and bar** has the rest, with a live preview: which quota of each account to show, the style, when to write the time it runs out, whether it opens on hover or on a click, on which screens, and where it sits.

## Usage

<div align="center">
<img src="docs/assets/usage.webp" width="820" alt="The Usage screen: tokens of the last 30 days by account and by day, a calendar of the year with the five biggest days, and the cost at API prices" />
</div>

*How much am I actually using, and on which days?* Every source that counts tokens is there:

| Source | Where the numbers come from | Notes |
| --- | --- | --- |
| **Codex** | ChatGPT account stats API | Tokens per day for the whole account |
| **Claude Code** | Local session transcripts (`~/.claude/projects`) | Read once per file; the split by model and cache gives the cost at API prices |
| **OpenCode** | Local session database | Tokens per day including cache and reasoning, plus the cost OpenCode recorded |
| **Cursor** | Cursor dashboard API | Tokens per day (GrokBot included), plus the usage cost of the billing cycle |
| **Devin** | Local `sessions.db` generation metrics | Measured input, output and cache tokens, without counting the context twice |

In the calendar, the color says which account you used most that day and its strength says how much, with your five biggest days numbered. Costs are what the same tokens would cost at API prices, never an invoice of your subscription. Accounts that only report a quota are named as such: OkTally does not make up tokens from percentages.

Daily totals are saved on every reading and never thrown away, so the calendar keeps the days a source has since forgotten: Claude Code deletes terminal conversations after 30 days by default, and Cursor only answers for the last 35.

## For AI agents

The app ships a small command that prints what the menu shows, for agents and scripts:

```console
$ /Applications/OkTally.app/Contents/Helpers/oktally
AI subscription quotas from OkTally, updated 12s ago. Most left first.

   97%  SuperGrok    Weekly 97%, renews in 3d 4h
   88%  Codex        5h session 100%, renews in 4h 10m | Weekly 88%, renews in 5d 1h
   41%  Claude Code  Weekly 41%, renews in 1d 3h
                     warning: Weekly runs out in about 14h at the current pace, before it renews
$12.40  OpenRouter
```

**Settings → Show quotas to agents** is all it takes for Claude Code and Codex: it installs a small skill (`~/.claude/skills/oktally` and `~/.agents/skills/oktally`) that tells them to check this before delegating work or picking a model. There is nothing to copy, your `CLAUDE.md` and `AGENTS.md` are not touched, and turning it off removes the skill.

Any other agent or script can run the command itself, and `--json` prints the same data for scripts. It only reads a local file that the app refreshes after every reading: it never opens the app, uses the network or touches a credential.

## Providers

| Provider | Sign-in | Quotas | Tokens | Cost |
| --- | --- | --- | :-: | :-: |
| **Claude Code** | OAuth, or one-click import of your existing CLI login | 5h session + weekly (+ Opus weekly) | ✅ local | ✅ API-equivalent |
| **Codex** | OAuth | Weekly + per-feature windows (e.g. Spark) | ✅ account | — |
| **GitHub Copilot** | **Zero-config** — reads your Copilot/gh CLI login | Chat, completions, premium | — | — |
| **Cursor** | **Zero-config** — reads your local Cursor session; falls back to the Cursor CLI session while the IDE is closed | Balance + billing-cycle % | ✅ account | ✅ reported usage cost |
| **GrokBot** | **Zero-config** — reuses the Cursor session (IDE or CLI) | Separate weekly GrokBot quota | included in Cursor | — |
| **Antigravity** | **Zero-config** — reads your Antigravity IDE login | Gemini + Claude/GPT groups, 5h + weekly | — | — |
| **Devin** | **Zero-config** — reads your local Devin credentials | Daily (when exposed by the plan) + weekly ACU windows | ✅ local | — |
| **SuperGrok** | OAuth device code | Weekly window | — | — |
| **OpenRouter** | API key | Credit balance | — | price table source |
| **MiniMax** | API key (global or China region) | 5h + weekly, worst-model-wins | — | — |
| **OpenCode** | API key + local database | 5h / weekly / monthly (estimated) | ✅ local | ✅ |
| **MiMo** | In-app web session (self-recovering) or manual estimate | Monthly plan | — | — |
| **Kiro** | Explicit Kiro CLI OIDC session import, isolated per account; adopts a fresh Kiro IDE/CLI session when the stored one expires | Precise monthly credits + plan + renewal | — | — |
| **Kimi Code** | Browser device-code OAuth, isolated per account | 5h, weekly/monthly windows + booster wallet when supplied | — | — |
| **Kimi / Moonshot API** | Global API key | Available USD balance, separate from Kimi Code | — | — |
| **GLM / Z.ai Coding Plan** | Global Coding Plan key | Coding/tool quota usage; renewal only when supplied | — | — |
| **GLM / Z.ai API** | Global API key | Access validation; balance/spending in provider portal | — | — |
| **Qwen / Model Studio** | Global Coding Plan or PAYG API key | Access validation; consumed quota/spending requires Console authentication | — | — |
| **DeepSeek API** | API key | Balance per currency | — | — |
| **Mistral Organization** | Admin API key from Backoffice | Organization monthly spending and limit (USD) | — | — |
| **Mistral API** | Standard API key | Access validation; spending requires the Admin connection | — | — |
| **Meta Muse / Spark API** | Meta Model API key | Access validation; total usage/balance in provider portal | — | — |
| **ElevenLabs** | API key (restricted keys need User → Read) | Plan credits + renewal | — | — |
| **Higgsfield** | Browser OAuth on the official MCP server | Monthly plan credits + renewal, from the balance and the latest plan refill | — | — |
| **Alibaba Cloud** | RAM AccessKey (`bss:DescribeCoupon`), international site | Credit coupons: share left, balance and expiry | — | — |
| **Compatible API** | Base URL + key of any OpenAI- or Anthropic-compatible service | Spending and limit when the gateway reports them (LiteLLM, One API / New API); otherwise access validation | — | — |

Add them in **Accounts → Add account**: paste a key and OkTally tells whose it is, or pick a name. A key is tested before it is saved. Keys and OAuth sessions are isolated by account ID in Keychain; duplicate keys/accounts are not enrolled again. Catalog validation never produces a synthetic quota. Any account can be removed, and removing one that is read from another app leaves your sign-in there alone.

For Kiro, sign in with `kiro-cli login`, then choose **Add account → Kiro → Bring from the Kiro CLI**. For another account, switch the CLI to it and do the same. The importer reads the CLI database once and does not modify it. Account identity includes the authenticated user and quota profile, so users sharing an organization profile remain separate. IDE Secret Storage and Social/Builder ID sessions without the required OIDC registration are not supported by this importer. The OIDC registration expires roughly every 90 days; when the stored copy can no longer refresh, OkTally adopts a working session of the same user and profile from the Kiro IDE or the Kiro CLI on its own, still without writing to Kiro's files.

**Cursor and GrokBot with the IDE closed.** Since Cursor 3.34 the IDE signs you in for about 25 hours at a time, and only the running IDE can renew that session. To keep Cursor and GrokBot updating while the IDE is closed, run `cursor-agent login` once in Terminal. OkTally then falls back to the Cursor CLI's own 60-day session — only when it belongs to the same account as the IDE — and renews it in place before it expires, the way the CLI itself does (DPoP-bound sessions included). The IDE's session is never touched.

Muse Code subscription monitoring is not enrolled in this release. MSP `usage/read` returns only the last observation made by its own host, and a fresh isolated host can return no usage. The experimental reader is covered by contract tests, but this does not establish live monitoring of another CLI process. Meta Model API credentials remain separate from subscription credentials.

**Self-recovering MiMo session.** The Xiaomi console session lives in a persistent in-app web view. When its short-lived STS cookie expires, OkTally transparently reloads the console and retries — you only log in again if the underlying Xiaomi SSO session actually dies.

**Schema-drift tolerant.** These are mostly undocumented APIs. OkTally decodes only the fields it consumes, treats them as optional whenever live traffic has shown `null`, and keeps showing the **last good reading**, with its age, when a new one fails.

## How it works

```mermaid
flowchart LR
    subgraph Providers["Provider plugins"]
        P1["Claude · Codex · Copilot · Cursor · GrokBot<br/>Antigravity · Devin · SuperGrok · OpenRouter<br/>MiniMax · OpenCode · MiMo"]
    end
    P1 -->|"ProviderSnapshot<br/>(QuotaShape)"| S[Scheduler]
    S --> DB[(SQLite history<br/>30 days in full, then daily)]
    S --> AE[Alert engine<br/>edge-triggered]
    AE --> N[Island and macOS<br/>notifications]
    DB --> FE[Pace forecast<br/>last 24 h, or your usual day]
    FE --> UI["Island · Menu bar · Menu<br/>Window"]
    S --> UI
    S --> CLI[oktally command<br/>agents and scripts]
    PE[Pricing engine<br/>OpenRouter price table] --> UI
```

Every provider is a plugin conforming to a single `UsageProvider` protocol and normalizes its data into one `QuotaShape` model — rolling window, periodic counter, credit balance, metered, or estimated — so the UI never has to special-case a vendor.

The forecast uses what you spent in the last 24 hours. For the hours the Mac was off, and right after a renewal, it uses your average day over the last whole cycle, so one quiet night does not turn into "100% to spare".

## Install

### DMG (recommended)

Requires a Mac with Apple silicon (M1 or newer) and macOS 26 (Tahoe) or later. Older macOS versions are no longer supported and will not receive updates.

1. Download the `.dmg` from the [latest release](https://github.com/OkamiOps/OkTally/releases/latest).
2. Open it and drag **OkTally** to Applications.
3. Open it. The app is notarized by Apple, so macOS only asks you to confirm that it came from the internet. (Up to 0.13 it blocks the first launch: **System Settings → Privacy & Security → Open Anyway**.)

From 0.14 on this is the last manual install: OkTally [updates itself](#updates).

### Build from source

Requires Xcode Command Line Tools with Swift 6.2 or newer (the manifest declares `swift-tools-version: 6.2`).

```bash
git clone https://github.com/OkamiOps/OkTally.git
cd OkTally
bash Scripts/build_app.sh    # builds .build/OkTally.app
```

To package it as a drag-to-install DMG: `bash Scripts/make_dmg.sh`.

> **Stable signing:** `build_app.sh` automatically signs with a stable identity — a self-signed `OkTally Dev` certificate if you created one, otherwise any **Apple Development** certificate already on the machine. Only when neither exists does it fall back to an ad-hoc signature, which changes the app's identity on every build and forces you to log in to providers again after each rebuild.

## Updates

OkTally is told the moment a new version is out (GitHub notifies a small server, `Server/updates`, and it notifies every open OkTally; nothing about your Mac is sent), downloads it in the background and restarts when none of its windows are open. Afterwards the menu tells you what changed, and your accounts stay connected. Both the download and the update feed must carry OkTally's signature, or nothing is installed.

**Settings → Update automatically** turns this off, and **Check now** is right below it. With it off, a button in the menu waits for your click.

## Getting started

1. Click OkTally in the menu bar. It lists the accounts already signed in on your Mac: one click connects them.
2. Add the others in **Accounts → Add account**, with a browser sign-in or an API key.
3. Drag the accounts into your order, wherever you see them.
4. Pick what stays in sight in **Island and bar**.
5. Choose the warnings in **Settings**, and drag the two marks that say how little is "little left".

## Development

```bash
swift test                        # 1000 unit tests
bash Scripts/readme_images.sh     # draws the images above again
```

Releases are cut on a Mac that has the team's Developer ID, a `notarytool` profile and the Sparkle key in its Keychain:

```bash
bash Scripts/release.sh 0.16.0-beta             # rehearsal: tests, builds, notarizes and checks
bash Scripts/release.sh 0.16.0-beta --publish   # the same, then publishes
```

On a Mac with nobody at the screen, `~/.config/oktally-release/env` can point the scripts at a separate keychain and key file, so nothing waits on a dialog. `Scripts/release.sh` lists the variables.

Publishing is updating: every installed OkTally reads `appcast.xml` from the latest GitHub release and moves to it within minutes. A release made any other way has no feed, and nobody updates until the next one.

| Directory | What lives there |
| --- | --- |
| `Sources/OkTally/Core` | `QuotaShape`, scheduler, forecast, alerts, the sentences and dates the app writes: pure and unit-tested |
| `Sources/OkTally/Plugins` | One folder per provider; each normalizes into `ProviderSnapshot` |
| `Sources/OkTally/App` | What the screens read: accounts, lanes, display settings, updates |
| `Sources/OkTally/UI` | The window, the menu, the island, the menu bar item, and the kit they are drawn with |
| `Sources/OkTally/Auth` | Sign-ins and the Keychain |
| `Sources/OkTally/Notifications` | Which warnings to give, and where they show up |
| `Sources/OkTally/Pricing` | Price table source and cost engine |
| `Sources/OkTally/Storage` | GRDB/SQLite quota readings and daily token totals |
| `Sources/OkTallyQuotas` | The `oktally` command |
| `docs/superpowers/` | Design documents and research notes |

## Privacy

Everything runs locally on your Mac.

- OAuth tokens and API keys are stored in the **macOS Keychain**, never in plaintext.
- Usage history lives in local **SQLite** databases: quota readings in full for 30 days and then one a day, and daily token totals until you remove the account.
- The `oktally` command reads a local file (`~/Library/Application Support/OkTally/quotas.json`) with quotas and account nicknames, never credentials or whole e-mail addresses.
- With **Show quotas to agents** on, OkTally writes one skill file for Claude Code and one for Codex. Turning it off deletes them.
- Claude Code, OpenCode and Devin tokens are read from files **already on your machine**. Nothing is uploaded.
- The only credential OkTally writes outside its own Keychain items is the **Cursor CLI session**, renewed in place (the CLI's Keychain items or `~/.cursor/auth.json`) so it does not expire. It is never deleted, and it is sent only to Cursor.
- No telemetry, no analytics, no servers of ours — OkTally talks to the providers' own APIs, to OpenRouter's public price table, and to GitHub to look for new versions.

## Roadmap

- [x] New design: a lane per account, one order, an island on any display
- [x] Automatic updates (signed, in the background)
- [x] Localization (English + Portuguese, the system language or your choice)
- [x] Antigravity as a zero-config provider
- [x] Notarized builds
- [ ] More zero-config providers (Gemini CLI)

## License

[MIT](LICENSE) © OkamiOps

The provider logos come from [lobe-icons](https://github.com/lobehub/lobe-icons) (MIT). The brands belong to their owners and are here only to say whose quota it is. The licenses of everything OkTally ships with are in [THIRD_PARTY_LICENSES.txt](THIRD_PARTY_LICENSES.txt).
