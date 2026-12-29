# Changelog

All notable changes to OkTally are documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.16.3-beta] — 2026-12-29

### Fixed

- **Kiro**: signing in to Kiro with another user of the same organization went unnoticed.
  OkTally kept reading its copy of the previous user's session, which still worked, and
  "Add account" hid the new sign-in because both share the organization's profile. The menu
  now says so and offers to add the new account; each one keeps its own history.
- When the stored Kiro session expires and Kiro is on another account, the message says that
  instead of asking to sign in to Kiro again.

## [0.16.2-beta] — 2026-12-29

### Changed

- OkTally no longer polls for updates. It keeps one idle connection to a small server
  (`Server/updates`), which GitHub notifies when a release is out. Only a build number is
  received. A check at launch and one a day remain as a fallback.

### Fixed

- **Alibaba Cloud**: coupons are read with `DescribeCoupon`. The older `QueryCashCoupons`
  answers `InternalError` on accounts that do have a valid coupon. The permission is now
  `bss:DescribeCoupon`.

## [0.16.1-beta] — 2026-12-29

### Changed

- OkTally looks for updates when it opens and every 10 minutes, instead of once an hour. It
  still downloads in the background and restarts when none of its windows are open.

### Fixed

- **Alibaba Cloud**: an AccessKey blocked by its Network ACL now says so, and any other
  refusal shows Alibaba's own error code instead of just "code 400".
- A failed API key test showed its error twice.

## [0.16.0-beta] — 2026-12-29

### Added

- **Alibaba Cloud**: what is left of the account's credit coupons and when they expire, read
  from the billing API with a RAM AccessKey that only needs `bss:DescribeCoupons`.
  International accounts only.
- **Compatible API**: any OpenAI- or Anthropic-compatible service, by base URL and key. The
  protocol is detected without generating text. Spending and limit appear when the gateway
  reports them to the key (LiteLLM, One API / New API); otherwise only access is verified.

### Fixed

- "100% left" now means nothing was used, and "0%" that nothing is left. Kiro at 10.59 of
  10,000 credits used to round up to 100%, as if the reading had not moved.

## [0.15.0-beta] — 2026-12-28

### Added

- **ElevenLabs**: plan credits used, limit and renewal date, with an API key. A restricted
  key without the User → Read permission says so instead of reading as an invalid key.
- **Higgsfield**: monthly plan credits, through a browser login on Higgsfield's official MCP
  server. The balance tool only reports what is left, so the cycle total and the renewal
  date come from the latest plan refill in the transaction history. Reading spends no
  credits.

## [0.14.0-beta] — 2026-12-28

### A new design

Every screen was drawn again around one question: will this quota last until it renews?

- **One lane per account**, in the account's own color, with the next days ahead of it. Strong
  color is what will be left over, weak color is what you will still use, red stripes are the
  time without quota, the dashed line is the forecast and the white pole is the renewal. Drag
  *now* to see any moment ahead.
- **One window** replaces the overview and the preferences: Horizon, Usage, Accounts, Island and
  bar, and Settings. What a setting changes is next to the setting, with a live preview.
- **The menu** has the chart of one account and a column for each, and says when it is the
  5-hour session that holds an account back.
- **The island shows up to four accounts** (it was two), or whoever is worst off, as bars,
  numbers or a line. Open, it lists every account: a click on a circle puts one on the island or
  takes it off. The menu bar item takes up to four as well.
- **One order everywhere**: drag an account on the island, in the menu or in the window and
  every place follows, with a few seconds to undo it. Or sort by what ends first, renews first
  or has least left.
- **Usage** shows the tokens of each account day by day, a calendar of the year with your five
  biggest days, the day of the week you use most, the cost at API prices and the split by
  model, for today, 30 days, 90 days or 12 months.
- **Accounts**: paste a key and OkTally tells whose it is. Accounts already signed in on this Mac
  come first, and an account whose key was refused or whose last reading is old says so.
- **Any account can be removed**, also MiMo, OpenCode and the ones read from an app on this Mac.
  Your sign-in in that app stays as it is, and *Add account* brings the account back.
- **Light and dark**, like the Mac or your choice, and a color of your own for any account.
- **Four text sizes**, two smaller and one larger than the usual, in *Settings*. Everything keeps
  its proportions, and the Mac's own screen and your monitor each remember their size: the window,
  the menu and the island use the one of the screen they are on.

### Added

- **OkTally updates itself**: it looks for a new version once an hour, downloads it in the
  background, checks the signature and restarts when none of its windows are open. It is
  off the menu bar for under a second, your accounts stay connected, and the menu then says
  what changed. *Settings → Update automatically* turns it off; with it off, a button in the
  menu waits for a click. An update is only accepted when both the file and the feed that
  announces it carry OkTally's signature. This replaces the daily check that only linked to
  the GitHub page.
- **A warning before a quota runs out**: when, at your pace, a weekly or monthly quota with half
  of it already used will end within a day and before it renews, one notification says when it
  ends, when it renews and which accounts still have quota. Once per renewal.
- **Three more warnings**: a quota that is back, one that is about to go unused (off at first)
  and an account that signed out. All six are in *Settings*, each with its own switch, and
  *Accounts* silences a single account. They also show up on the island for a few seconds.
- **Quotas for your AI agents**: the app ships an `oktally` command that prints how much each
  account has left, most left first, when it renews and what is about to run out (`--json`
  for scripts). *Settings → Show quotas to agents* installs a skill that has Claude Code and
  Codex check it before they pick a model. There is nothing to copy, and no `CLAUDE.md` or
  `AGENTS.md` is touched.
- **Open with your Mac**: the menu asks once, and *Settings* changes it. This replaces
  `Scripts/install_launch_agent.sh`.
- **Choose the language**: Portuguese, English or the system's, applied right away.

### Changed

- **The forecast does not start over at each renewal**: it still uses the last 24 hours, and for
  the hours the Mac was off, or right after a renewal, your average day over the last whole
  cycle. One quiet night no longer turns into "100% to spare".
- **The notification thresholds are now two marks** on how much is left, 30% and 10% at first,
  that you drag in *Settings*. The ones you had are carried over.
- **Token history is kept for good**: daily totals were rebuilt from sources that forget
  (Claude Code deletes terminal conversations after 30 days by default, Cursor answers for
  the last 35). They are now saved on every reading, and read every six hours even if nobody
  opens the menu. Quota readings keep full detail for 30 days, then one a day.
- **Notarized builds**: the app and the DMG are signed with a Developer ID and checked by
  Apple, so macOS opens them without a detour through System Settings.
- **Logins survive the change of signing certificate**: macOS ties each Keychain item to the
  app that saved it, and that tie named one exact certificate. On the first launch of this
  version the items are saved once more under a rule that accepts any certificate of the
  same team. Items that belong to other apps (Cursor's and Antigravity's logins) keep the
  old tie, so macOS may ask for your password once for each of them.
- **Releases are cut with `Scripts/release.sh`**, on a Mac that holds the team certificate and
  the update key. The GitHub workflow no longer publishes: without them, its builds would
  sign everyone out. It now runs the tests.
- **English is the fallback language**: a Mac set to neither English nor Portuguese used to
  show Portuguese.

### Removed

- The eight-week heatmap that stood in for tokens with percentage points of quota. Accounts that
  do not report tokens are now simply named as such.

### Fixed

- **OpenCode 2 usage was missing**: OpenCode moved to new tables that OkTally did not read,
  so spend and tokens stopped counting. They are now read per answer, which also puts each
  token on the day it was used instead of the day the conversation was last resumed, and
  leaves answers paid through another provider's account out of the OpenCode plan's quota.
- **A database that failed to open was deleted**, and 30 days of history with it. A damaged
  file is now set aside, and one that is only busy is left alone.
- **"Last 30 days" counted days with usage**, not days of the calendar.
- **Keychain password dialog at launch**: importing an existing Claude Code login on startup
  was meant to give up silently when macOS wanted a confirmation, but the dialog still
  opened and held the app until it was answered.
- **A refused OpenRouter or MiniMax key** showed an error code. It now asks for a new key.
- **A MiMo session that had ended for good** kept saying it would be back on the next reading,
  and starting the app again reset the wait. After a day without a reading it asks you to sign in.
- Alert titles used the provider's raw window name ("semanal" in an English app).

## [0.13.0-beta] — 2026-12-16

### Added

- **Cursor and GrokBot keep updating with the IDE closed**: since Cursor 3.34 the IDE
  session lasts about 25 hours and only the running IDE can renew it, so a day with
  Cursor closed froze both providers. OkTally now falls back to the Cursor CLI's own
  60-day session (`cursor-agent login`), only when it belongs to the same account as the
  IDE, and goes back to the IDE session as soon as it is valid again.
- **The Cursor CLI session renews itself**: `cursor-agent` only renews its session in the
  last minutes and only while it runs, so in practice it expired. OkTally renews it in
  place once it is past half its life, with the CLI's own token call, in both places the
  CLI keeps it: the macOS Keychain (its default store, written through
  `/usr/bin/security`, so no permission prompt) and `~/.cursor/auth.json`. Writes are
  compare-and-swap, so a renewal by the CLI itself is never overwritten. DPoP-bound
  sessions are renewed the way the CLI does it: an ES256 proof signed with the CLI's own
  key, the rotated refresh token stored, and one retry on the server's clock. Errors never
  delete anything and retry after an hour.
- **Kiro picks up a fresh session on its own**: the Kiro OIDC registration expires
  roughly every 90 days, after which the imported copy could no longer refresh and the
  account had to be imported again. OkTally now adopts a working session of the same user
  and profile from the Kiro IDE or Kiro CLI, validated against the usage API first, and
  writes nothing to Kiro's files.

### Changed

- **GrokBot refreshes every 2 minutes** instead of every 10.
- **Expired Cursor session message**: a 401 now says the session expired and how to fix
  it (open Cursor, or run `cursor-agent login` for a session that doesn't need the IDE),
  and keeps the last snapshot on screen instead of a bare "error 401".

### Fixed

- **Cursor and GrokBot "not detected" while Cursor is closed**: when the IDE quits it
  removes the WAL side files of its `state.vscdb`, and a read-only SQLite open then failed.
  OkTally now falls back to a connection locked with `PRAGMA query_only`, which can recreate
  those files but refuses any write to Cursor's database.
- **Antigravity quota thrown away when one host refuses**: the sandbox Cloud Code host
  started answering 403 while the main host kept returning the quota. A credential is now
  only treated as rejected when no host accepts it.
- **Render tests depending on the monitor**: windows used by the image-based tests (and
  by the README screenshot renderer) inherited the screen's color profile, so 12 tests
  failed on the built-in Retina display (Display P3) and passed on external monitors. They
  now use a fixed color profile and give the same result on any screen.

## [0.12.1-beta] — 2026-12-02

_Never published as its own release; its fix ships in 0.13.0-beta._

### Fixed

- **Antigravity session detection**: OkTally now reads the live Antigravity 2.x login from
  the macOS Keychain (service `gemini`, account `antigravity-acp`) instead of relying only
  on the legacy `state.vscdb` blob. That blob belongs to the IDE 1.x era and can be frozen
  with a revoked refresh token (`invalid_grant`), which produced a false "login rejected —
  sign in" state even while the desktop app was happily authenticated. The legacy database
  remains as a fallback for older IDE installs, and a denied Keychain prompt is never
  repeated within the same run.

## [0.12.0-beta] — 2026-11-25

### Added

- **Measured token analytics for Cursor and Devin**: the Analytics tab now reads
  Cursor dashboard usage (including GrokBot categories, with billing-cycle cost)
  and Devin generation metrics from the local `sessions.db`. Cursor daily detail
  uses the recent window its API reliably exposes instead of pretending to have
  unsupported annual history.
- **Cost-aware analytics aggregation**: measured/reported costs and API-equivalent
  estimates are labelled separately and summed only as a clearly marked known-cost
  total, never as an invoice.
- **Quota-derived usage statistics**: providers without token counters no longer
  have empty detail pages. OkTally derives consumption from its own persisted quota
  snapshots in percentage points, shows current usage plus 24-hour/7-day consumption,
  and renders an eight-week consumption heatmap. Reset drops are never counted as
  negative consumption and quota is never converted into fake token counts.
- **Claude API-equivalent cost**: per-model input, output, cache-read and cache-write
  tokens (including separate 5-minute/1-hour cache write TTLs) are preserved from
  local transcripts and priced through the current OpenRouter table with resilient
  model alias matching.

### Changed

- **Overview redesign**: the bottleneck hero carries provider identity, reset state
  and seven-day history, followed by a compact fleet-health summary. The quota list
  is now a visual grid of pressure-colored cards rather than a long table, grouped
  by watch/comfortable/balance state.
- **Preferences redesign**: General is split into focused Appearance, Menu, Alerts
  and System sections. Provider/subscription panes now use a richer connection hero
  with quota ring plus separate Connection and Account cards instead of an undifferentiated
  native form stack.

### Fixed

- **Analytics period filters only changing the chart**: the 30d/90d/12mo selection now
  recomputes the visible period total, daily peak and provider share, so the indicators
  describe the same window as the graph.
- **Claude analytics appearing permanently stuck**: local transcript scanning now uses
  memory-mapped binary filtering, skips repeated streaming rows before JSON parsing and
  parses files in parallel. Concurrent dashboard/detail openings also share one scan
  instead of starting duplicate multi-GB scans. The first scan is still a real local
  scan, but it now completes in seconds rather than looking like a frozen loader.
- **Analytics absence looking like a loading failure**: providers without usable token
  counters now say so explicitly in their detail page, and a source that returns no data
  is marked unavailable instead of spinning forever.
- **Overview readability at wide sizes**: quota bars now use the pressure color rather
  than provider identity (which made comfortable quotas look critical), rows/cards have
  hover feedback, and flat seven-day histories no longer draw a large empty chart.
- **OpenCode analytics cost double-estimation**: the Analytics tab now uses the
  cost already recorded in OpenCode's local database instead of pricing the same
  tokens again through the public table.

## [0.11.0-beta] — 2026-11-25

### Added

- **Devin as a zero-config machine provider**: OkTally reads the local Devin
  credentials and reports the daily ACU window when the plan exposes one plus
  the weekly ACU window, reset time and plan label. Devin is machine-local, so
  it appears automatically and cannot be added as a separate extra account.
- **Schema-drift tolerant Cursor/GrokBot collection**: Cursor billing usage and
  GrokBot quota are now read by field meaning instead of one rigid JSON shape.
  They accept wrapped responses, snake_case variants, numeric strings and the
  percent/remaining/spend forms Cursor has already used, while malformed or
  empty payloads fail visibly instead of silently producing fake zero usage.

### Fixed

- **Cursor and GrokBot usage freezes when the IDE session read is transiently
  unavailable**: encrypted Cursor session tokens are decrypted through the Safe
  Storage key without blocking all polling on one keychain request, cached per
  encrypted value, and reused only while the same encrypted session remains on
  disk. A denied keychain prompt is no longer repeated for the same token, while
  a genuinely rotated session is decrypted again.
- **Antigravity Gemini quota falsely full or missing after IDE/API updates**:
  the client now identifies itself with current Antigravity metadata, resolves
  the Google Cloud Code project explicitly, calls project-scoped quota retrieval,
  accepts nested/wrapped quota forms, and queries Cloud Code daily, sandbox and
  production hosts. Buckets are merged conservatively, keeping the most-used
  value so a host returning an incorrectly full bucket cannot hide real usage.

## [0.10.2-beta] — 2026-11-02

### Fixed

- **Codex usage stays frozen after the stored session stops working**: a 401 or 403
  from the usage API now refreshes the OkTally login once and retries. If that
  still fails and `~/.codex/auth.json` belongs to the same account (same account id
  or e-mail), OkTally reads usage with the CLI access token only. It never uses or
  rotates the CLI refresh token, and a different account's CLI login is ignored.
  A 401 or 403 that both paths fail is shown as needing reconnect, instead of
  leaving the last snapshot on screen looking healthy.

## [0.10.1-beta] — 2026-10-31

### Fixed

- **Claude usage stops updating even after reconnecting**: the usage API can return
  `five_hour: null` while still reporting valid weekly usage. OkTally now accepts
  missing or null usage windows independently, so an unavailable window no longer
  prevents the others from updating. It only shows windows actually reported by the
  API; missing data is never shown as zero usage. If no supported window is available,
  the last successful snapshot is preserved and the fetch is reported as a failure.

## [0.10.0-beta] — 2026-10-26

### Added

- **Extra Cursor accounts (with their GrokBot)**: an extra Cursor account signs in
  through Cursor's browser login and gets OkTally's own session, so switching accounts
  in the Cursor app doesn't affect it. Each extra Cursor account brings its own GrokBot
  card. The session lasts about 60 days; after that the account asks to reconnect.
- **Extra Antigravity accounts**: an extra Antigravity account signs in to Google
  with OkTally's own login (the IDE's account keeps being read from the IDE). The add
  screen warns that signing in outside the IDE may violate Antigravity's terms.
- **Multiple API-key accounts — OpenRouter, MiniMax**: add another key as its own
  account (MiniMax keeps a region per account). The same key is recognised by a
  one-way fingerprint and never added twice; OpenRouter accounts are labelled with the
  key's name from OpenRouter. OpenCode stays single-account: its numbers are a local
  estimate shared by the whole Mac.
- **Multiple accounts per provider — Claude, Codex, SuperGrok**: the "+" next to
  Accounts in Preferences adds a second (third…) account of the same provider. Each one
  signs in on its own, keeps its own credential in the Keychain, and appears side by side
  with the others, labelled by the e-mail discovered after login. Adding the same
  account twice is refused. Codex analytics are per account. Codex sign-in uses the
  fixed port 1455, so only one Codex sign-in can run at a time.
- **Sibling accounts are told apart everywhere**: the second account of a provider gets
  a numbered glyph in the menu bar and notch wings ("C2"), and its label (nickname,
  e-mail or key name) follows it into the popover, notch panel, pins, pickers, forecast,
  analytics and notifications. People with one account per provider see no change.
- **Account nicknames and e-mail labels**: every account pane in Preferences has an
  Account section with the e-mail OkTally discovered after login and an editable
  nickname. A nickname shows everywhere the account does ("Claude Code · Work") —
  sidebar, popover, notch, pins and notifications. Accounts that aren't tied to an
  app installed on this Mac can be removed, together with their history and pins.
- **New providers — Kiro, Kimi Code, Kimi/Moonshot API, GLM/Z.ai, Qwen, DeepSeek,
  Mistral, Meta Muse/Spark API**: add them through **Settings → Add account…**. Kiro
  imports the `kiro-cli` OIDC session (precise monthly credits, plan and renewal) and
  renews it when it expires; Kimi Code signs in with a browser device code. API-key
  connections validate the key before saving it and never show a made-up quota when the
  provider only confirms access.
- **Primary quota per account**: Preferences → Account has a "Primary quota" picker
  (automatic or any window from the last snapshot). In automatic, Codex now promotes the
  tightest general window (5h or weekly) instead of always the weekly one. Secondary
  windows get their own bar, coloured by usage, instead of a footnote.
- **Hover on every Analytics chart**: one shared tooltip shows the exact numbers under
  the cursor.
- **Hide accounts from the popover**: a per-account choice that only affects the popover;
  pins, notch and alerts keep tracking it.

### Fixed

- **Cursor and GrokBot stuck on "error (code 401)"**: Cursor 3.27 encrypts its saved
  session token. OkTally now decrypts it with the key Cursor keeps in the Keychain. The
  first time, macOS asks whether OkTally may read "Cursor Safe Storage". Choose
  **Always Allow**.
- **MiMo no longer disconnects on its own**: one failed session recovery used to log the
  account out for good; it now retries and only asks to sign in after repeated failures.
- **Opening OkTally no longer waits on the Claude CLI Keychain prompt**.
- **Claude login and reconnect controls stay reachable in Settings**.
- **Notch panel shows up to 8 entries** (was 5).
- **Account removal is clean**: removing an account no longer leaves its key, region,
  interval or a half-identified "zombie" account behind, and an account removed during a
  refresh doesn't save or alert afterwards.

## [0.9.6-beta] — 2026-08-29

### Added

- **Custom account order in Preferences**: drag the Contas sidebar into the
  order you want. The same sequence is used in Overview, the popover, the
  notch, and Analytics. Newly added providers land at the end.

### Fixed

- **Codex weekly quota is the representative window**: Spark-specific Codex
  windows no longer steal the primary slot in the popover, notch, and Overview
  when a Weekly window exists.

## [0.9.5-beta] — 2026-08-28

### Added

- **Quota pace forecasts for every renewable weekly and monthly limit**: OkTally now
  learns from the last 24 hours of local history, compares the projected exhaustion date
  with the real renewal date, and tells you whether to slow down, hold pace, or use more.
  The highest-risk forecast stays expanded while every other eligible provider/model
  keeps its own compact two-bar pace view in the popover. The Overview includes the full
  forecast chart and lets you choose a specific quota or automatic risk selection.

### Changed

- **The popover is wider and pace cards are readable at a glance**: inline guidance now
  uses larger type, thicker bars, and more spacing without turning every model into a
  full-size card.
- **Safe-rate guidance is directional**: a risky quota says “Reduce to no more than…”,
  an on-pace quota shows a neutral target, and a quota with headroom says “You can use up
  to…”. The rate calculation is unchanged; the copy now matches the forecast state.

### Fixed

- **GrokBot remains visible across transient Cursor reads**: a temporary failure while
  refreshing the shared local Cursor session no longer makes the already-known GrokBot
  quota disappear from the popover or Overview.

## [0.9.4-beta] — 2026-08-28

### Added

- **GrokBot as a separate zero-config provider**: OkTally now reuses the local Cursor
  session to read the dedicated weekly GrokBot quota and reset date. It appears as its
  own provider in the popover, overview, Preferences, menu-bar/notch selectors and
  local history, without duplicating credentials or mixing it with Cursor's billing
  cycle.

## [0.9.3-beta] — 2026-08-19

### Fixed

- **No more neon green at mid-scale**: the usage color scale rotated hue through green
  when crossing the long yellow→blue arc, so ~50 % remaining (e.g. Codex at 50 %) showed
  a green brighter than the 85 %+ green — the middle of the scale looked like the
  healthiest state. Long-arc segments now crossfade without borrowed hues: yellow fades
  out, blue fades in through a short saturation dip, and 50 % reads as blue. The scale
  preview bar is now sampled every 1 % so the junction renders faithfully.

## [0.9.2-beta] — 2026-08-19

### Added

- **Pick what each spot shows**: the notch's left wing, its right wing and the menu bar
  value are now three independent selectors in Preferences ▸ Menu bar. Each one is either
  "Automatic (most critical)" — the previous behaviour, still the default — or a specific
  provider window. Idle, each notch wing shows an identity chip plus that quota's
  remaining value (the minimal ticks are gone). A chosen quota that stops existing (a
  logged-out provider) quietly falls back to automatic.

- **Analytics tab redesigned as a dashboard**: hero block with today's usage and a
  sparkline, streak and daily-peak stat cards, a per-provider stacked bar chart
  (30 d / 90 d / 12 m), a provider list with balance/share sparklines, a share donut,
  and a strip of the tightest quotas across all providers.
- The usage heatmap now fills the available width and gained a legend.
- Alert thresholds now include **50 %** and **80 %** alongside the existing 70 / 90 / 100 %.
- **Notch panel** on the MacBook's built-in display: a black panel continuous with the
  notch, with rounded "wing" corners. Idle it hugs the notch with one chosen quota on
  each side of the cutout (identity chip + remaining value); hovering springs it open
  into a dense row per quota (identity chip, bar, % remaining, reset countdown); clicking
  opens the full popover anchored under the notch. The **Notch panel** switch in
  Preferences ▸ Menu bar turns the whole thing off.
- **Floating island** when no screen has a notch (clamshell, external monitors, iMac):
  the same panel draws itself whole as a black pill hugging the top of the primary
  display — flat on top, wing-rounded below. It can be dragged along the menu bar
  (position remembered per display, snapping back to center), double-clicked to
  re-center, and behaves exactly like the notch panel on hover and click.
- **Continuous bottom bar** across the closed panel: one thin edge-to-edge progress bar
  under the notch (or island) showing the remaining share of a chosen quota, colored by
  the danger scale. On notched screens the panel now extends a computed shelf *below*
  the physical cutout, because the hardware hole is deeper than `safeAreaInsets.top`
  admits on scaled resolutions — without the shelf, the middle of the bar sat behind
  the cutout, where the LCD has no pixels.
- **Hero card is now a fifth selectable slot**: the popover's big number can be pinned
  to a specific provider window (or left on "Automatic — most critical"), alongside the
  two notch wings, the bottom bar and the menu bar value.
- **Continuous usage color scale**, replacing the three fixed steps: values now blend
  smoothly from healthy to warning to critical, and the two boundary thresholds are
  editable in Preferences.

### Changed

- **The menu bar now carries a single number.** It used to print one segment per pinned
  window (`C100 X56 ▷56 G99 M84`), which was unreadable at 11 pt in the system bar. It
  now shows the official brand symbol plus the *tightest* quota only, and that number is
  neutral gray unless it is actually running out (amber, then magenta) — the rest moved
  to the notch panel and the popover.
- **Menu bar popover rebuilt around one hero and a dense provider list.** The tightest
  window across all providers gets the only display-size number, a danger-colored bar
  and its own tinted block; every other provider becomes a single compact row —
  identity chip, name, window, countdown, percentage — with its extra windows hanging
  underneath. The two-column grid of equal rings is gone, along with the ragged
  column bottoms, the duplicated numbers (a ring saying "26" beside "26% left"), the
  hero provider repeated as a card, the flat sparklines and the truncated labels.
  Provider color now paints the chip and the bar while green/amber/red is reserved for
  the numbers, and the 480 pt fold shows the hero plus eight providers instead of four.
- **System requirement is now macOS 26 (Tahoe).** Older macOS versions no longer
  receive updates — the bump unlocks Liquid Glass and the new Swift Charts APIs used
  throughout the redesign.
- **Preferences rebuilt** with native grouped forms and auto-save: fields commit on
  their own as you edit them, the "Save" buttons are gone, and each provider pane now
  has an explicit "Remove key" button instead of an implicit clear-on-blank.
- Popover, Overview, Provider detail, and Preferences now share the same design system:
  colors, typography, and card chrome all come from one place, and Liquid Glass is used
  for the popover chrome — header, today strip, and action bar. Glass stays off the
  dashboards and detail cards, where it would sit behind dense numbers and charts. The
  notch panel is the deliberate exception: solid black, no glass, so it reads as the
  notch itself.

### Fixed

- **Menu bar symbol was nearly invisible**: the label is a non-template `NSImage` (the
  only way coloured numbers survive), so macOS never adapted its colour — it was drawn in
  a fixed mid grey (~5.5:1 against the dark bar, where neighbouring system icons sit at
  ~17:1). The ink is now chosen per bar appearance (~15:1 both ways) and the symbol grew
  from 13 to 15 pt.

- **The app bundle now carries its own resource bundle.** `build_app.sh` never copied
  it, so translations and bundled assets only resolved through SwiftPM's fallback to an
  absolute path inside `.build` on the building machine — copying the `.app` elsewhere
  (or deleting `.build`) would have crashed it on the first translated string.

- **Cursor survives the API's new billing schema**: Cursor silently dropped
  `totalSpend` from its usage payload, which froze the card on stale data with "The
  data couldn't be read because it is missing". The decoder now treats the field as
  optional and derives the spend from the remaining fields.
- **Hovering the floating island no longer crashes the app.**
- **The notch panel stays on the notched screen** when an external monitor is plugged
  in (the library's own screen observer used to steal the window to `screens[0]`).

### Internal

- **DynamicNotchKit is now vendored** (`Vendor/DynamicNotchKit`, MIT, was 1.1.0): the
  stock compact panel is exactly as tall as the notch, so a continuous bottom bar was
  physically impossible — the patch adds a configurable shelf below the cutout, sized
  per screen mode from the panel's native pixel rows.

## [0.9.1-beta] — 2026-08-12

### Added

- **Plan badges** (Pro/Free/Business/Enterprise) on provider cards, overview cards and detail pages — populated by Codex (`plan_type`) and GitHub Copilot (SKU-based tier rules).
- **Update check**: OkTally checks GitHub Releases once a day and shows an orange "vX available" chip in the popover header linking to the release page. (Chosen over Sparkle deliberately: without notarization, auto-install would hit Gatekeeper anyway.)
- **English localization** (164 strings): the UI now follows the system language — English or Portuguese; dates and month labels localize too.
- **Antigravity provider** (zero-config): reads the Antigravity IDE login from its local state database, refreshes the Google OAuth token, and reports the Gemini and Claude/GPT quota groups (5h + weekly windows) from the Cloud Code quota-summary API.
- Plan badges extended to **Claude** (OAuth profile → Pro/Max/Team/Enterprise) and **Cursor** (membership type from the local session — Pro/Free/Pro Student).

## [0.9.0-beta] — 2026-08-12

### Changed

- **Stable code signing.** `build_app.sh` now signs with the first available stable identity — a self-signed `OkTally Dev` certificate, falling back to any **Apple Development** certificate on the machine — instead of requiring `OkTally Dev` specifically. This DMG is signed with a stable identity, so **Keychain logins now survive app updates**.

### Upgrade note

- Coming from 0.8.0-beta (which was ad-hoc signed), macOS treats this build as a new app the first time it touches the Keychain: reconnect OAuth providers and re-save API keys once, clicking **Always Allow** on Keychain prompts. From this version on, logins persist across updates.

## [0.8.0-beta] — 2026-08-12

First public release. Everything below is new.

### Providers

- **Claude Code** — OAuth (PKCE) or one-click import of the existing Claude Code CLI login; 5h session, weekly and Opus-weekly windows.
- **Codex** — OAuth; weekly + per-feature windows labelled by their real duration (e.g. `GPT-5.3-Codex-Spark (Semanal)`).
- **GitHub Copilot** — zero-config: reads the Copilot IDE plugin or `gh` CLI login already on the Mac; chat / completions / premium windows with reset dates.
- **Cursor** — zero-config: reads the local Cursor app session; balance + billing-cycle usage.
- **SuperGrok** — OAuth device-code flow; weekly window.
- **OpenRouter** — API key; credit balance.
- **MiniMax** — API key with global/China region toggle; 5h + weekly windows, worst-model-wins.
- **OpenCode** — API key + local database; estimated 5h / weekly / monthly windows against plan budgets.
- **MiMo** — persistent in-app Xiaomi web session with automatic recovery on expired STS cookies, or manual allowance entry.

### Menu bar & popover

- Colored, multi-pin menu bar label (`C 78 · X 86`) rendered as a real image so colors survive; automatic worst-window mode when nothing is pinned; pins persist and are reorderable.
- Popover with bottleneck hero gauge, two-column provider cards with ring gauges, friendly Portuguese window labels, per-card 24h sparkline, quiet problem rows with **Reconectar/Configurar** actions that deep-link the right Preferences pane.
- First-launch onboarding empty state with a call-to-action instead of eight gray rows.
- Smooth 0.3s animations on rings, bars and sparklines; monospaced digits everywhere numbers change.

### Overview window & analytics

- **Visão geral** window: sidebar navigation, KPI row (providers · bottleneck · estimated cost), bottleneck-first provider cards with capsule bars, per-provider detail pages with 7-day trends.
- **Análise** tab aggregating token usage across sources into stat chips (lifetime, daily peak, longest task, streaks, today/yesterday/30 days) and a GitHub-style contributions heatmap with per-day tooltips.
- Analytics sources: Codex account stats (ChatGPT profile API), Claude Code local transcripts (incremental per-file cache; input+output+cache tokens), OpenCode local session database.

### Alerts & history

- Edge-triggered alert engine with **user-configurable thresholds** (70/90/100% checkboxes + low-balance USD field) and a master notifications toggle.
- Usage history persisted to SQLite with a 30-day retention policy; sparklines and trends read from it.
- Last-known-good data survives failed polls and app relaunches, with an "updated X ago" staleness caption.

### Cost estimates

- Pricing engine wired to OpenRouter's public model price table (1h cache) with suffix-based model-id fallback; OpenCode reports per-model token totals, rendered as "Custo est. (30d)" on cards.

### Reliability & privacy

- Schema-drift-tolerant decoding for undocumented provider APIs (only consumed fields, optional wherever live traffic showed null).
- Secrets in the macOS Keychain only (with silent migration from legacy plaintext locations); usage data stays local; no telemetry.
- Tri-state provider status (connected / needs reauth / not configured) so an expired login is never painted as "broken" or hidden as "fine".

[0.13.0-beta]: https://github.com/OkamiOps/OkTally/releases/tag/v0.13.0-beta
[0.12.1-beta]: https://github.com/OkamiOps/OkTally/releases/tag/v0.13.0-beta
[0.12.0-beta]: https://github.com/OkamiOps/OkTally/releases/tag/v0.12.0-beta
[0.11.0-beta]: https://github.com/OkamiOps/OkTally/releases/tag/v0.11.0-beta
[0.10.2-beta]: https://github.com/OkamiOps/OkTally/releases/tag/v0.10.2-beta
[0.10.1-beta]: https://github.com/OkamiOps/OkTally/releases/tag/v0.10.1-beta
[0.10.0-beta]: https://github.com/OkamiOps/OkTally/releases/tag/v0.10.0-beta
[0.9.6-beta]: https://github.com/OkamiOps/OkTally/releases/tag/v0.9.6-beta
[0.9.5-beta]: https://github.com/OkamiOps/OkTally/releases/tag/v0.9.5-beta
[0.9.4-beta]: https://github.com/OkamiOps/OkTally/releases/tag/v0.9.4-beta
[0.9.3-beta]: https://github.com/OkamiOps/OkTally/releases/tag/v0.9.3-beta
[0.9.2-beta]: https://github.com/OkamiOps/OkTally/releases/tag/v0.9.2-beta
[0.9.1-beta]: https://github.com/OkamiOps/OkTally/releases/tag/v0.9.1-beta
[0.9.0-beta]: https://github.com/OkamiOps/OkTally/releases/tag/v0.9.0-beta
[0.8.0-beta]: https://github.com/OkamiOps/OkTally/releases/tag/v0.8.0-beta
