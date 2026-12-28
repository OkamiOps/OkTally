<div align="center">

# OkTally

**Jedes KI-Abo-Kontingent in der macOS-Menüleiste — bevor du gegen die Wand läufst.**

[![Platform](https://img.shields.io/badge/Plattform-macOS%2026%2B-black?style=flat&logo=apple)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.9-F05138?style=flat&logo=swift&logoColor=white)](https://swift.org)
[![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF?style=flat)](https://developer.apple.com/xcode/swiftui/)
[![License](https://img.shields.io/badge/Lizenz-MIT-blue?style=flat)](LICENSE)
[![Release](https://img.shields.io/github/v/release/OkamiOps/OkTally?include_prereleases&style=flat&color=orange)](https://github.com/OkamiOps/OkTally/releases)
[![Tests](https://img.shields.io/badge/Tests-1038%20bestanden-brightgreen?style=flat)](#entwicklung)
[![No telemetry](https://img.shields.io/badge/Telemetrie-keine-success?style=flat)](#datenschutz)

[English](README.md) | **Deutsch** | [Français](README.fr.md) | [Português (BR)](README.pt-BR.md)

<br />

<img src="docs/assets/menubar.png" width="260" alt="OkTally-Menüleiste mit mehreren angehefteten Kontingentfenstern" />

<br />
<br />

<img src="docs/assets/popover.png" width="410" alt="OkTally-Popover mit erweiterter Kontingentprognose und kompakten Pace-Balken für jedes erneuerbare Provider- und Modelllimit" />

<sub>Alle Screenshots zeigen Demo-Daten.</sub>

</div>

---

## Warum OkTally

Abo-basierte KI-Tools warnen nicht. Das 5-Stunden-Fenster von Claude Code schließt mitten im Refactoring, das Wochenlimit fällt auf einen Donnerstag, und das erste Anzeichen ist die Meldung *„Limit erreicht"*. Währenddessen liegt Kontingent auf einem anderen Abo ungenutzt herum, weil nichts dir sagt, dass es da ist.

OkTally ist eine **native macOS-Menüleisten-App**, die all diese Kontingente auf einen Blick sichtbar hält — ein farbiger Streifen in der Menüleiste, ein Popover mit dem Gesamtbild, ein Übersichtsfenster mit Nutzungsanalyse und eine Benachrichtigung, **bevor** es leer ist statt danach.

## Funktionen auf einen Blick

| | Funktion | Was sie tut |
| :-: | --- | --- |
| 📌 | **Eine Zahl in der Leiste** | Beliebig viele Fenster anheften; die Menüleiste zeigt das Markensymbol und das *knappste* Fenster, gefärbt nur wenn es eng wird |
| ↕️ | **Eigene Konto-Reihenfolge** | Konten in Einstellungen ▸ Contas per Drag-and-drop sortieren; Übersicht, Popover, Notch und Analyse folgen |
| 🕳️ | **Notch-Panel** | Auf dem eingebauten MacBook-Display: ein schwarzes Panel am Notch — schmale Striche im Ruhezustand, volle Kontingentzeilen beim Hover, Popover per Klick |
| 🎯 | **Engpass-zuerst-Popover** | Das riskanteste Limit erhält eine erweiterte Prognose; dichte Provider-/Modellzeilen behalten darunter ihre eigenen kompakten Pace-Balken |
| 📈 | **24h-Pace-Prognosen** | Wochen- und Monatslimits vergleichen den jüngsten Verbrauch mit der Erneuerung und empfehlen langsamer, gleich schnell oder schneller zu nutzen |
| 🪟 | **Übersichtsfenster** | Sidebar, KPI-Zeile (Provider · Engpass · geschätzte Kosten), Kapselbalken pro Fenster, 7-Tage-Trends |
| 📊 | **Analyse-Tab** | Token-Statistiken + GitHub-artige Heatmap über Cursor, Devin, Codex, Claude Code und OpenCode — Streaks, Tagesspitze, heute/gestern/30 Tage und bekannte Kosten |
| 🔔 | **Konfigurierbare Alarme** | Warnung bis zu einen Tag, bevor ein Kontingent ausgeht, samt Konten mit Reserve; dazu macOS-Benachrichtigungen bei 70/90/100 % (deine Wahl) und USD-Schwelle für niedriges Guthaben — einmal pro Überschreitung |
| 🤖 | **Kontingente für deine Agenten** | Der mitgelieferte Befehl `/Applications/OkTally.app/Contents/Helpers/oktally` zeigt Claude Code, Codex und anderen Agenten, welches Konto noch Reserve hat. Die passende Anweisung für `CLAUDE.md` oder `AGENTS.md` kopierst du unter **Preferences → General → System** |
| 💰 | **Kostenschätzung** | Lokale Token-Zahlen × öffentliche OpenRouter-Preistabelle → „geschätzte Kosten (30d)" auf der Karte |
| 🧲 | **Zero-Config-Erkennung** | Cursor, GrokBot, GitHub Copilot, Antigravity und Devin werden aus vorhandenen Logins erkannt |
| 🔐 | **Geheimnisse nur im Schlüsselbund** | OAuth-Tokens und API-Keys nie im Klartext; alles läuft lokal |

## Das Übersichtsfenster

<div align="center">
<img src="docs/assets/overview.png" width="640" alt="Übersichtsfenster mit KPI-Karten und Engpass-zuerst-Provider-Karten" />
</div>

Über das Popover öffnen („Visão geral"). Die Sidebar listet jeden Provider mit Live-Status-Punkt; der Hauptbereich beginnt mit aktuellem Engpass und Flottenzustand und verwandelt dann jedes Kontingentfenster in eine druckfarben codierte Karte, gruppiert nach Beobachtung, komfortabel und Guthaben. In breiten Fenstern entsteht so ein kompaktes Kartenraster statt einer langen Tabelle.

## Der Analyse-Tab

<div align="center">
<img src="docs/assets/analytics.png" width="560" alt="Analyse-Tab mit Statistik-Chips und Nutzungs-Heatmap" />
</div>

| Quelle | Woher die Zahlen kommen | Hinweise |
| --- | --- | --- |
| **Codex** | Konto-Statistik-API (ChatGPT) | Echte Lifetime-Tokens, längste Aufgabe, Streaks |
| **Claude Code** | Lokale Transkripte (`~/.claude/projects`) | Inkrementeller Datei-Cache — erster Scan dauert etwas, danach <0,1s |
| **OpenCode** | Lokale Sitzungsdatenbank | Tokens pro Tag inkl. Cache/Reasoning plus lokal gespeicherte Kosten |
| **Cursor** | Cursor-Dashboard-API | Tägliche Tokens des aktuellen Detailfensters (inkl. GrokBot-Kategorien) plus Nutzungskosten des Billing-Zyklus |
| **Devin** | Generierungsmetriken der lokalen `sessions.db` | Gemessene Input/Output/Cache-Tokens ohne doppelte Kontextsumme |

Der **Analyse**-Tab summiert alle Tokenquellen in eine Heatmap + Chips (Gesamt, Tagesspitze, aktueller/längster Streak, heute, gestern, 30 Tage), mit Aufschlüsselung pro Provider. Lokale und provider-gemeldete Zahlen sind gemessene Fakten, wo verfügbar; API-äquivalente Preise sind als Schätzung markiert — nichts wird als Abo-Rechnung dargestellt.

Provider-Detailseiten bleiben nicht leer, wenn keine Tokens verfügbar sind. Hat OkTally nur Kontingent-Snapshots, leitet es daraus einen ehrlichen Verbrauchstrend in Prozentpunkten ab und zeigt ihn als Heatmap über acht Wochen. Kontingent wird nie in falsche Tokenzahlen umgerechnet.

## Provider

| Provider | Auth | Kontingentfenster | Analyse | Kosten |
| --- | --- | --- | :-: | :-: |
| **Claude Code** | OAuth oder Ein-Klick-Import des CLI-Logins | 5h-Session + wöchentlich (+ Opus) | ✅ lokal | ✅ API-äquivalent |
| **Codex** | OAuth | Wöchentlich + Feature-Fenster (z. B. Spark) | ✅ Konto | — |
| **GitHub Copilot** | **Zero-Config** — liest Copilot/gh-CLI-Login | Chat, Completions, Premium | — | — |
| **Cursor** | **Zero-Config** — liest lokale Cursor-Session; nutzt die Cursor-CLI-Session, solange die IDE geschlossen ist | Guthaben + Zyklus-% | ✅ Konto | ✅ gemeldete Nutzungskosten |
| **GrokBot** | **Zero-Config** — nutzt die Cursor-Session (IDE oder CLI) mit | Separates wöchentliches GrokBot-Kontingent | in Cursor enthalten | — |
| **Antigravity** | **Zero-Config** — liest den Antigravity-IDE-Login | Gemini- und Claude/GPT-Gruppen, 5h + wöchentlich | — | — |
| **Devin** | **Zero-Config** — liest lokale Devin-Credentials | Täglich (falls der Plan es anzeigt) + wöchentliche ACU-Fenster | ✅ lokal | — |
| **SuperGrok** | OAuth Device Code | Wochenfenster | — | — |
| **OpenRouter** | API-Key | Guthaben | — | Preisquelle |
| **MiniMax** | API-Key (global oder China) | 5h + wöchentlich | — | — |
| **OpenCode** | API-Key + lokale DB | 5h / wöchentlich / monatlich (geschätzt) | ✅ lokal | ✅ |
| **MiMo** | In-App-Websession (selbstheilend) oder manuell | Monatsplan | — | — |
| **Kiro** | Expliziter Import der Kiro-CLI-OIDC-Session, pro Konto isoliert; übernimmt eine frische Kiro-IDE/CLI-Session, wenn die gespeicherte abläuft | Genaue Monatscredits + Plan + Verlängerung | — | — |
| **Kimi Code** | Device-Code-OAuth im Browser, pro Konto isoliert | 5h, Wochen-/Monatsfenster + Booster-Guthaben, sofern geliefert | — | — |
| **Kimi / Moonshot API** | Globaler API-Key | Verfügbares USD-Guthaben, getrennt von Kimi Code | — | — |
| **GLM / Z.ai Coding Plan** | Globaler Coding-Plan-Key | Coding-/Tool-Kontingent; Verlängerung nur, wenn geliefert | — | — |
| **GLM / Z.ai API** | Globaler API-Key | Zugangsprüfung; Guthaben/Ausgaben im Anbieterportal | — | — |
| **Qwen / Model Studio** | Globaler Coding-Plan- oder PAYG-Key | Zugangsprüfung; Verbrauch/Ausgaben erfordern Console-Login | — | — |
| **DeepSeek API** | API-Key | Guthaben pro Währung | — | — |
| **Mistral Organization** | Admin-API-Key aus dem Backoffice | Monatliche Ausgaben und Limit der Organisation (USD) | — | — |
| **Mistral API** | Standard-API-Key | Zugangsprüfung; Ausgaben erfordern die Admin-Verbindung | — | — |
| **Meta Muse / Spark API** | Meta-Model-API-Key | Zugangsprüfung; Gesamtnutzung/Guthaben im Anbieterportal | — | — |

Diese Konten über **Preferences → Add account…** anlegen. Neue API-Verbindungen prüfen den Key vor dem Speichern. Keys und OAuth-Sessions liegen pro Konto-ID isoliert im Schlüsselbund; doppelte Keys/Konten werden nicht erneut angelegt. Die Katalogprüfung erzeugt nie ein künstliches Kontingent.

Für Kiro mit `kiro-cli login` anmelden und **Kiro → Import from Kiro CLI** wählen. Der Importer liest die CLI-Datenbank einmal und verändert sie nicht. Die OIDC-Registrierung läuft etwa alle 90 Tage ab; kann die gespeicherte Kopie nicht mehr erneuern, übernimmt OkTally selbstständig eine gültige Session desselben Nutzers und Profils aus der Kiro-IDE oder der Kiro-CLI — weiterhin ohne in Kiros Dateien zu schreiben.

**Cursor und GrokBot bei geschlossener IDE.** Seit Cursor 3.34 meldet die IDE dich jeweils für rund 25 Stunden an, und nur die laufende IDE kann diese Session erneuern. Damit Cursor und GrokBot auch bei geschlossener IDE aktuell bleiben, einmal `cursor-agent login` im Terminal ausführen. OkTally nutzt dann die eigene 60-Tage-Session der Cursor-CLI — nur wenn sie zum selben Konto wie die IDE gehört — und erneuert sie vor dem Ablauf an Ort und Stelle, so wie die CLI selbst (auch DPoP-gebundene Sessions). Die Session der IDE wird nie angefasst.

**Schema-Drift-tolerant.** Größtenteils undokumentierte APIs: OkTally dekodiert nur konsumierte Felder, behandelt sie als optional, wo Live-Traffic `null` gezeigt hat, und zeigt bei fehlgeschlagenem Poll die **letzten guten Daten** (mit „aktualisiert vor X").

## Installation

### DMG (empfohlen)

Erfordert macOS 26 (Tahoe) oder neuer. Ältere macOS-Versionen werden nicht mehr unterstützt und erhalten keine Updates mehr.

1. Die `.dmg` der [neuesten Version](https://github.com/OkamiOps/OkTally/releases/latest) laden.
2. Öffnen und **OkTally** nach Programme ziehen.
3. Öffnen. Die App ist von Apple notarisiert, macOS fragt nur nach, ob du die Datei aus dem Internet öffnen möchtest. (Bis 0.13 blockiert macOS den ersten Start: **Systemeinstellungen → Datenschutz & Sicherheit → Dennoch öffnen**.)

Ab 0.14 war das die letzte Installation von Hand: OkTally sucht stündlich nach einer neuen Version, lädt sie im Hintergrund, prüft die Signatur und startet neu, sobald keines seiner Fenster offen ist. Abschalten unter **Preferences → General → System**.

### Aus dem Quellcode

Benötigt Xcode Command Line Tools mit Swift 6.2+ (das Manifest verlangt `swift-tools-version: 6.2`).

```bash
git clone https://github.com/OkamiOps/OkTally.git
cd OkTally
bash Scripts/build_app.sh    # baut .build/OkTally.app
```

> **Empfohlen:** ein selbstsigniertes Zertifikat namens `OkTally Dev` anlegen (Schlüsselbundverwaltung → Zertifikatsassistent), sonst invalidieren Ad-hoc-Signaturen bei jedem Build die Keychain-ACLs.

## Erste Schritte

1. OkTally in der Menüleiste anklicken — der erste Start zeigt einen **Provider-verbinden**-Aufruf.
2. In den **Einstellungen** jeden genutzten Provider verbinden — OAuth, API-Key oder gar nichts (Cursor/GrokBot/Copilot/Devin).
3. Konten unter **Einstellungen → Contas** in die gewünschte Reihenfolge ziehen.
4. Im Popover die wichtigen Fenster mit dem Pin-Symbol anheften.
5. Alarmschwellen (70/90/100 % + Guthaben) unter **Einstellungen → Allgemein** anpassen.
6. **Visão geral** für das volle Dashboard und den **Análise**-Tab öffnen.

## Entwicklung

```bash
swift test    # 1038 Unit-Tests
```

Jeder Provider ist ein Plugin hinter einem einzigen `UsageProvider`-Protokoll und normalisiert in ein `QuotaShape`-Modell, damit die UI nie einen Anbieter als Sonderfall behandeln muss. Designdokumente liegen in `docs/superpowers/`.

## Datenschutz

Alles läuft lokal auf deinem Mac.

- OAuth-Tokens und API-Keys liegen im **macOS-Schlüsselbund**, nie im Klartext.
- Die Nutzungshistorie liegt in einer lokalen **SQLite**-Datenbank (Kontingente 30 Tage vollständig, danach ein Wert pro Tag; Token-Tagessummen dauerhaft).
- Claude-Code-/OpenCode-Analyse liest Dateien, **die schon auf deinem Rechner sind** — nichts wird hochgeladen.
- Die einzige Zugangsinformation, die OkTally außerhalb seiner eigenen Schlüsselbund-Einträge schreibt, ist die **Cursor-CLI-Session**: Sie wird an Ort und Stelle erneuert (in den Schlüsselbund-Einträgen der CLI oder in `~/.cursor/auth.json`), damit sie nicht abläuft. Sie wird nie gelöscht und nur an Cursor gesendet.
- Keine Telemetrie, keine Analytics, keine externen Server.

## Lizenz

[MIT](LICENSE) © OkamiOps
