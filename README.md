<div align="center">

# OkTally

**Every AI coding subscription quota, in your macOS menu bar — before you hit the wall.**

[![Platform](https://img.shields.io/badge/platform-macOS%2026%2B-black?style=flat&logo=apple)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.9-F05138?style=flat&logo=swift&logoColor=white)](https://swift.org)
[![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF?style=flat)](https://developer.apple.com/xcode/swiftui/)
[![License](https://img.shields.io/badge/license-MIT-blue?style=flat)](LICENSE)
[![Release](https://img.shields.io/github/v/release/OkamiOps/OkTally?include_prereleases&style=flat&color=orange)](https://github.com/OkamiOps/OkTally/releases)
[![Tests](https://img.shields.io/badge/tests-1038%20passing-brightgreen?style=flat)](#development)
[![No telemetry](https://img.shields.io/badge/telemetry-none-success?style=flat)](#privacy)

**English** | [Deutsch](README.de.md) | [Français](README.fr.md) | [Português (BR)](README.pt-BR.md)

<br />

<img src="docs/assets/menubar.png" width="150" alt="OkTally menu bar label: brand symbol and the tightest quota" />

<br />
<br />

<img src="docs/assets/notch-expanded.png" width="560" alt="OkTally notch panel expanded, with one dense row per pinned quota" />

<br />
<br />

<img src="docs/assets/island-collapsed.png" width="360" alt="OkTally floating island: a black pill at the top of an external display, one quota on each side of the brand mark and a continuous bar underneath" />

<sub>No notch — external monitor, closed lid, iMac? The same panel becomes a floating island.</sub>

<br />
<br />

<img src="docs/assets/popover.png" width="410" alt="OkTally popover with an expanded quota forecast and compact pace bars for every renewable provider and model" />

<sub>All screenshots use demo data.</sub>

</div>

---

## Why OkTally

Subscription AI tools don't warn you. Claude Code's 5-hour window closes mid-refactor, the weekly cap lands on a Thursday, and the first sign of trouble is a *"you've reached your limit"* message. Meanwhile the quota you *do* have sitting on another subscription goes unused, because nothing tells you it's there.

OkTally is a **native macOS menu bar app** that keeps every one of those quotas visible at a glance — one colored strip in the menu bar, one popover with the full picture, a full overview window with usage analytics, and a notification **before** you run out instead of after.

## Features at a glance

| | Feature | What it does |
| :-: | --- | --- |
| 📌 | **One number in the bar** | Pin any number of quota windows; the menu bar shows the brand symbol plus the *tightest* one, colored only when it is running out |
| ↕️ | **Custom account order** | Drag the Contas list in Preferences into the order you want; Overview, popover, notch and Analytics follow |
| 🕳️ | **Notch panel** | On the MacBook's built-in display, a black panel hugging the notch: one quota of your choosing on each wing when idle, full quota rows on hover, the popover on click |
| 🎯 | **Bottleneck-first popover** | The highest-risk quota gets one expanded forecast; dense provider/model rows keep their own compact pace bars below |
| 📈 | **24h pace forecasts** | Weekly and monthly limits compare your recent burn rate with the renewal date and say whether to slow down, hold pace, or use more |
| 🪟 | **Overview window** | Sidebar navigation, KPI row (providers · bottleneck · estimated cost), capsule bars per window, 7-day trends per provider |
| 📊 | **Analytics tab** | Token stats + GitHub-style usage heatmap across Cursor, Devin, Codex, Claude Code and OpenCode — streaks, daily peak, today/yesterday/30 days and known cost, kept for good |
| 🔔 | **Configurable alerts** | A warning up to a day before a quota runs out, naming who still has some left, plus notifications at 70/90/100% (your pick) and a low-balance USD threshold — once per crossing, not once per poll |
| 🤖 | **Quotas for your agents** | A bundled `oktally` command tells Claude Code, Codex and other agents which account to spend — [see below](#for-ai-agents) |
| 💰 | **Cost estimates** | Measured provider/local cost where available, plus clearly marked API-equivalent estimates from OpenRouter's public price table |
| 🧲 | **Zero-config detection** | Cursor, GrokBot, GitHub Copilot, Antigravity and Devin are picked up from the logins already on your Mac — nothing to paste |
| 🔐 | **Keychain-only secrets** | OAuth tokens and API keys never touch plaintext; everything runs locally |

## The overview window

<div align="center">
<img src="docs/assets/overview.png" width="640" alt="Overview window with KPI cards and bottleneck-first provider cards" />
</div>

Open it from the popover ("Visão geral"). The sidebar lists every provider with a live status dot; the main area starts with the current bottleneck and fleet health, then turns every quota window into a pressure-colored card grouped by watch list, comfortable quotas and balances. Wide windows use a compact card grid instead of a long table.

## The analytics tab

<div align="center">
<img src="docs/assets/analytics.png" width="560" alt="Analytics tab with token stat chips and GitHub-style usage heatmap" />
</div>

One panel that answers *"how much am I actually using?"* across every source that exposes token data:

| Source | Where the numbers come from | Notes |
| --- | --- | --- |
| **Codex** | ChatGPT account stats API | True lifetime tokens, longest task, streaks |
| **Claude Code** | Local session transcripts (`~/.claude/projects`) | Incremental per-file cache; model/cache breakdown powers API-equivalent cost |
| **OpenCode** | Local session database | Tokens per day including cache/reasoning plus the cost OpenCode recorded locally |
| **Cursor** | Cursor dashboard API | Daily tokens for the recent detailed window (GrokBot categories included) plus billing-cycle usage cost |
| **Devin** | Local `sessions.db` generation metrics | Measured input/output/cache tokens without summing context totals twice |

The **Análise** tab sums all token sources into one heatmap + stat chips (lifetime, daily peak, current/longest streak, today, yesterday, last 30 days), with a per-provider breakdown below. Local and provider-reported numbers are measured facts where available; API-equivalent prices are marked as estimates — neither is presented as a subscription invoice.

Provider detail pages do not stay empty when tokens are unavailable. If OkTally only has quota snapshots, it derives an honest consumption trend in percentage-point units from the history already recorded on the machine and renders it as an eight-week heatmap. Quota is never converted into fake token counts.

Daily totals are saved on every reading and never thrown away, so the heatmap keeps the days a source has since forgotten: Claude Code deletes terminal conversations after 30 days by default, and Cursor only answers for the last 35.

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

**Preferences → General → System → Copy instruction** gives you the paragraph to paste into `CLAUDE.md` or `AGENTS.md`, so your agents check it before picking a model. `--json` prints the same data for scripts. The command only reads a local file that the app refreshes after every reading: it never opens the app, uses the network or touches a credential.

## Providers

| Provider | Auth | Quota windows | Analytics | Cost est. |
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

Add these accounts through **Preferences → Add account…**. New API connections validate a candidate key before saving it. Keys and OAuth sessions are isolated by account ID in Keychain; duplicate keys/accounts are not enrolled again. Catalog validation never produces a synthetic quota.

For Kiro, sign in with `kiro-cli login`, then choose **Kiro → Import from Kiro CLI**. Switch the CLI account and repeat **Add account** for another account. The importer reads the CLI database once and does not modify it. Account identity includes the authenticated user and quota profile, so users sharing an organization profile remain separate. IDE Secret Storage and Social/Builder ID sessions without the required OIDC registration are not supported by this importer. The OIDC registration expires roughly every 90 days; when the stored copy can no longer refresh, OkTally adopts a working session of the same user and profile from the Kiro IDE or the Kiro CLI on its own, still without writing to Kiro's files.

**Cursor and GrokBot with the IDE closed.** Since Cursor 3.34 the IDE signs you in for about 25 hours at a time, and only the running IDE can renew that session. To keep Cursor and GrokBot updating while the IDE is closed, run `cursor-agent login` once in Terminal. OkTally then falls back to the Cursor CLI's own 60-day session — only when it belongs to the same account as the IDE — and renews it in place before it expires, the way the CLI itself does (DPoP-bound sessions included). The IDE's session is never touched.

Muse Code subscription monitoring is not enrolled in this release. MSP `usage/read` returns only the last observation made by its own host, and a fresh isolated host can return no usage. The experimental reader is covered by contract tests, but this does not establish live monitoring of another CLI process. Meta Model API credentials remain separate from subscription credentials.

**Self-recovering MiMo session.** The Xiaomi console session lives in a persistent in-app web view. When its short-lived STS cookie expires, OkTally transparently reloads the console and retries — you only log in again if the underlying Xiaomi SSO session actually dies.

**Schema-drift tolerant.** These are mostly undocumented APIs. OkTally decodes only the fields it consumes, treats them as optional whenever live traffic has shown `null`, and keeps showing the **last known good data** (with an "updated X ago" caption) when a poll fails.

## How it works

```mermaid
flowchart LR
    subgraph Providers["Provider plugins"]
        P1["Claude · Codex · Copilot · Cursor · GrokBot<br/>Antigravity · Devin · SuperGrok · OpenRouter<br/>MiniMax · OpenCode · MiMo"]
    end
    P1 -->|"ProviderSnapshot<br/>(QuotaShape)"| S[Scheduler]
    S --> DB[(SQLite history<br/>30 days in full, then daily)]
    S --> AE[Alert engine<br/>edge-triggered]
    AE --> N[macOS notifications]
    DB --> FE[24h pace forecast<br/>weekly + monthly]
    FE --> UI["Menu bar · Popover<br/>Overview window · Analytics"]
    S --> UI
    PE[Pricing engine<br/>OpenRouter price table] --> UI
```

Every provider is a plugin conforming to a single `UsageProvider` protocol and normalizes its data into one `QuotaShape` model — rolling window, periodic counter, credit balance, metered, or estimated — so the UI never has to special-case a vendor.

## Install

### DMG (recommended)

Requires macOS 26 (Tahoe) or later. Older macOS versions are no longer supported and will not receive updates.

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

OkTally looks for a new version once an hour, downloads it in the background and restarts when none of its windows are open. Afterwards the menu tells you what changed, and your accounts stay connected. Both the download and the update feed must carry OkTally's signature, or nothing is installed.

**Preferences → General → System** turns this off or checks right away. With it off, a notice in the menu waits for your click.

## Getting started

1. Click the OkTally item in the menu bar — first launch shows a **connect your first provider** call-to-action and asks whether to open with your Mac.
2. Open **Preferences** and connect each provider you use — OAuth login, API key, or nothing at all for Cursor/GrokBot/Copilot/Devin.
3. Drag accounts in **Preferences → Contas** into the order you want.
4. Back in the popover, pin the windows you care about with the pin icon.
5. Tune alert thresholds (70/90/100% + low balance) in **Preferences → General**.
6. Open **Visão geral** for the full dashboard and the **Análise** tab.

## Development

```bash
swift test    # 1038 unit tests
```

Releases are cut on a Mac that has the team's Developer ID, a `notarytool` profile and the Sparkle key in its Keychain:

```bash
bash Scripts/release.sh 0.14.0-beta             # rehearsal: tests, builds, notarizes and checks
bash Scripts/release.sh 0.14.0-beta --publish   # the same, then publishes
```

Publishing is updating: every installed OkTally reads `appcast.xml` from the latest GitHub release and moves to it within the hour. A release made any other way has no feed, and nobody updates until the next one.

| Directory | What lives there |
| --- | --- |
| `Sources/OkTally/Core` | `QuotaShape`, scheduler, forecast engine, alerts, history & analytics models — pure and unit-tested |
| `Sources/OkTally/Plugins` | One folder per provider; each normalizes into `ProviderSnapshot` |
| `Sources/OkTally/UI` | Popover, per-quota pace, forecast chart, overview, analytics and palette |
| `Sources/OkTally/Pricing` | Price table source + cost engine |
| `Sources/OkTally/Storage` | GRDB/SQLite snapshot history with retention |
| `docs/superpowers/` | Design documents and research notes |

## Privacy

Everything runs locally on your Mac.

- OAuth tokens and API keys are stored in the **macOS Keychain**, never in plaintext.
- Usage history lives in local **SQLite** databases: quota readings in full for 30 days and then one a day, and daily token totals until you remove the account.
- The `oktally` command reads a local file (`~/Library/Application Support/OkTally/quotas.json`) with quotas and account nicknames, never credentials or whole e-mail addresses.
- Claude Code / OpenCode analytics read files **already on your machine** — nothing is uploaded.
- The only credential OkTally writes outside its own Keychain items is the **Cursor CLI session**, renewed in place (the CLI's Keychain items or `~/.cursor/auth.json`) so it does not expire. It is never deleted, and it is sent only to Cursor.
- No telemetry, no analytics, no servers of ours — OkTally talks to the providers' own APIs, to OpenRouter's public price table, and to GitHub to look for new versions.

## Roadmap

- [x] Plan badges (Pro/Free/Business) on provider cards
- [x] Automatic updates (signed, in the background)
- [x] Localization (English + Portuguese, the system language or your choice)
- [x] Antigravity as a zero-config provider
- [x] Notarized builds
- [ ] More zero-config providers (Gemini CLI)

## License

[MIT](LICENSE) © OkamiOps
