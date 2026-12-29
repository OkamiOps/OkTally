<div align="center">

# OkTally

**Jedes KI-Abo-Kontingent in der macOS-Menüleiste, bevor du gegen die Wand läufst.**

[![Platform](https://img.shields.io/badge/Plattform-macOS%2026%2B-black?style=flat&logo=apple)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.9-F05138?style=flat&logo=swift&logoColor=white)](https://swift.org)
[![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF?style=flat)](https://developer.apple.com/xcode/swiftui/)
[![License](https://img.shields.io/badge/Lizenz-MIT-blue?style=flat)](LICENSE)
[![Release](https://img.shields.io/github/v/release/OkamiOps/OkTally?include_prereleases&style=flat&color=orange)](https://github.com/OkamiOps/OkTally/releases)
[![Tests](https://img.shields.io/badge/Tests-1000%20bestanden-brightgreen?style=flat)](#entwicklung)
[![No telemetry](https://img.shields.io/badge/Telemetrie-keine-success?style=flat)](#datenschutz)

[English](README.md) | **Deutsch** | [Français](README.fr.md) | [Português (BR)](README.pt-BR.md)

<br />

<img src="docs/assets/desktop.webp" alt="OkTally auf einem Mac: die Insel oben am Bildschirm, der Eintrag in der Menüleiste, das offene Menü und das Fenster mit einer farbigen Bahn pro Konto" />

<sub>Alle Bilder zeigen Demo-Daten. Die App spricht Englisch und Portugiesisch.</sub>

</div>

---

## Warum OkTally

Abo-basierte KI-Tools warnen nicht. Das 5-Stunden-Fenster von Claude Code schließt mitten im Refactoring, das Wochenlimit fällt auf einen Donnerstag, und das erste Anzeichen ist die Meldung *„Limit erreicht"*. Währenddessen liegt Kontingent auf einem anderen Abo ungenutzt herum, weil nichts dir sagt, dass es da ist.

OkTally ist eine **native macOS-Menüleisten-App**, die alle Kontingente im Blick behält: wie viel übrig ist, wann es bei deinem Tempo ausgeht und wann es sich erneuert. Sie warnt dich, **bevor** es leer ist, statt danach.

## Eine Bahn lesen

Jedes Konto hat seine eigene Farbe und seine eigene Bahn, mit den nächsten Tagen vor sich.

| Du siehst | Es bedeutet |
| --- | --- |
| **Kräftige Farbe** | Was bei der Erneuerung übrig bleibt |
| **Blasse Farbe** | Was du bis dahin noch verbrauchst |
| **Rote Streifen** | Wie lange du ohne Kontingent bist |
| **Gestrichelte Linie** | Die Prognose, mit deinem Tempo der letzten 24 Stunden |
| **Weißer Pfosten** | Wann es sich erneuert |

Zieh den Griff **now**, um jeden Moment der nächsten Tage zu sehen.

## Funktionen auf einen Blick

| | Funktion | Was sie tut |
| :-: | --- | --- |
| 🌅 | **Horizon** | Alle Konten auf einer Zeitachse von 3, 7 oder 30 Tagen. Ein Klick zeigt, wie viel du pro Tag verbrauchst, wie viel drin ist, wann es ausgeht und wie lange du ohne wärst |
| 🏝️ | **Insel** | Bis zu vier Konten immer sichtbar am oberen Bildschirmrand: um den Notch des MacBooks herum, auf jedem anderen Display schwebend. Als Balken, Zahlen oder Linie. Beim Hover zeigt sie alle |
| 📌 | **Eintrag in der Menüleiste** | Die gewählten Konten als Zahlen oder Balken, oder einfach das knappste. Die Uhrzeit erscheint nur, wenn es nicht reicht |
| 📋 | **Menü** | Einen Klick entfernt: das Diagramm eines Kontos und eine Säule für jedes, mit der 5-Stunden-Session, wenn sie dich bremst |
| ↕️ | **Eine Reihenfolge überall** | Ein Konto auf der Insel, im Menü oder im Fenster ziehen, und alle Orte folgen |
| 🎨 | **Farbe mit Bedeutung** | Wem das Kontingent gehört, in einer Farbe deiner Wahl, oder wie viel übrig ist, auf einer Skala, die du festlegst |
| 🔎 | **Eine Größe pro Bildschirm** | Vier Textgrößen, eine für den Bildschirm des Macs und eine für den Monitor. Fenster, Menü und Insel folgen ihr |
| 📊 | **Usage** | Tokens pro Tag für Claude Code, Codex, Cursor, Devin und OpenCode, ein Jahreskalender, deine größten Tage und der Preis nach API-Tarif, dauerhaft gespeichert |
| 🔔 | **Sechs Warnungen** | Reicht nicht bis zur Erneuerung, wenig übrig, wieder da, bleibt ungenutzt, niedriges Guthaben, abgemeldet. Jede hat ihren Schalter, einzelne Konten lassen sich stummschalten |
| 🤖 | **Kontingente für deine Agenten** | **Settings → Show quotas to agents** installiert einen kleinen Skill für Claude Code und Codex; sie sehen dann vor der Modellwahl nach. Nichts zu kopieren, `CLAUDE.md` und `AGENTS.md` bleiben unberührt. Andere Agenten und Skripte rufen `/Applications/OkTally.app/Contents/Helpers/oktally` auf |
| 🧲 | **Nichts einzufügen** | Bereits angemeldete Konten werden beim ersten Start gefunden: Cursor, GrokBot, Claude Code, GitHub Copilot, Antigravity, Devin und OpenCode |
| 🔄 | **Aktualisiert sich selbst** | Lädt im Hintergrund, prüft die Signatur und startet neu, wenn du es nicht benutzt |
| 🔐 | **Geheimnisse nur im Schlüsselbund** | OAuth-Tokens und API-Keys nie im Klartext; alles läuft lokal |

## Die Insel und die Menüleiste

<div align="center">
<img src="docs/assets/island.webp" width="720" alt="Die offene Insel: jedes Konto mit Rest, 5-Stunden-Session, Erneuerung und einem Kreis, um es auf die Insel zu setzen" />
</div>

Fahr mit der Maus über die Insel, und alle Konten sind da. Ein Klick auf einen Kreis setzt ein Konto auf die Insel oder nimmt es herunter; eine Zeile ziehen ändert die Reihenfolge.

<div align="center">
<img src="docs/assets/surfaces.webp" width="820" alt="Der Bildschirm Island and bar: Live-Vorschau, eine Karte pro Konto sowie Stil, Displays und Platz der Insel" />
</div>

**Island and bar** hat den Rest, mit Live-Vorschau: welches Kontingent jedes Kontos, Stil, wann die Uhrzeit erscheint, Öffnen per Hover oder Klick, auf welchen Displays und an welcher Stelle.

## Verbrauch

<div align="center">
<img src="docs/assets/usage.webp" width="820" alt="Der Bildschirm Usage: Tokens der letzten 30 Tage pro Konto und Tag, ein Jahreskalender mit den fünf größten Tagen und der Preis nach API-Tarif" />
</div>

| Quelle | Woher die Zahlen kommen | Hinweise |
| --- | --- | --- |
| **Codex** | Konto-Statistik-API (ChatGPT) | Tokens pro Tag für das ganze Konto |
| **Claude Code** | Lokale Transkripte (`~/.claude/projects`) | Jede Datei wird einmal gelesen; die Aufteilung nach Modell und Cache ergibt den API-Preis |
| **OpenCode** | Lokale Sitzungsdatenbank | Tokens pro Tag inkl. Cache/Reasoning plus lokal gespeicherte Kosten |
| **Cursor** | Cursor-Dashboard-API | Tokens pro Tag (inkl. GrokBot) plus Nutzungskosten des Abrechnungszyklus |
| **Devin** | Generierungsmetriken der lokalen `sessions.db` | Gemessene Input-, Output- und Cache-Tokens ohne doppelten Kontext |

Im Kalender sagt die Farbe, welches Konto du an dem Tag am meisten genutzt hast, und ihre Stärke, wie viel; deine fünf größten Tage sind nummeriert. Kosten sind der Preis derselben Tokens nach API-Tarif, nie eine Abo-Rechnung. Konten, die nur ein Kontingent melden, werden so genannt: OkTally erfindet keine Tokens aus Prozentwerten.

Tagessummen werden bei jeder Messung gespeichert und nie verworfen. So behält der Kalender auch Tage, die eine Quelle vergessen hat: Claude Code löscht Terminal-Unterhaltungen standardmäßig nach 30 Tagen, Cursor antwortet nur für die letzten 35.

## Provider

| Provider | Anmeldung | Kontingente | Tokens | Kosten |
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
| **ElevenLabs** | API-Key (eingeschränkte Keys brauchen User → Read) | Plan-Credits + Erneuerung | — | — |
| **Higgsfield** | Browser-OAuth beim offiziellen MCP-Server | Monatliche Plan-Credits + Erneuerung, aus Guthaben und letzter Plan-Aufladung | — | — |
| **Alibaba Cloud** | RAM-AccessKey (`bss:DescribeCoupon`), internationale Website | Guthaben-Coupons: Rest, Saldo und Ablaufdatum | — | — |
| **Kompatible API** | Basis-URL + Key eines OpenAI- oder Anthropic-kompatiblen Dienstes | Ausgaben und Limit, wenn das Gateway sie meldet (LiteLLM, One API / New API); sonst nur Zugriffsprüfung | — | — |

Konten unter **Accounts → Add account** anlegen: einen Key einfügen, und OkTally erkennt, wem er gehört, oder einen Namen wählen. Der Key wird vor dem Speichern geprüft. Keys und OAuth-Sessions liegen pro Konto-ID isoliert im Schlüsselbund; doppelte Keys/Konten werden nicht erneut angelegt. Die Katalogprüfung erzeugt nie ein künstliches Kontingent.

Für Kiro mit `kiro-cli login` anmelden und **Add account → Kiro → Bring from the Kiro CLI** wählen. Der Importer liest die CLI-Datenbank einmal und verändert sie nicht. Die OIDC-Registrierung läuft etwa alle 90 Tage ab; kann die gespeicherte Kopie nicht mehr erneuern, übernimmt OkTally selbstständig eine gültige Session desselben Nutzers und Profils aus der Kiro-IDE oder der Kiro-CLI — weiterhin ohne in Kiros Dateien zu schreiben.

**Cursor und GrokBot bei geschlossener IDE.** Seit Cursor 3.34 meldet die IDE dich jeweils für rund 25 Stunden an, und nur die laufende IDE kann diese Session erneuern. Damit Cursor und GrokBot auch bei geschlossener IDE aktuell bleiben, einmal `cursor-agent login` im Terminal ausführen. OkTally nutzt dann die eigene 60-Tage-Session der Cursor-CLI — nur wenn sie zum selben Konto wie die IDE gehört — und erneuert sie vor dem Ablauf an Ort und Stelle, so wie die CLI selbst (auch DPoP-gebundene Sessions). Die Session der IDE wird nie angefasst.

**Schema-Drift-tolerant.** Größtenteils undokumentierte APIs: OkTally dekodiert nur konsumierte Felder, behandelt sie als optional, wo Live-Traffic `null` gezeigt hat, und zeigt die **letzte gute Messung** mit ihrem Alter, wenn eine neue fehlschlägt.

## Installation

### DMG (empfohlen)

Erfordert einen Mac mit Apple-Chip (M1 oder neuer) und macOS 26 (Tahoe) oder neuer. Ältere macOS-Versionen werden nicht mehr unterstützt und erhalten keine Updates mehr.

1. Die `.dmg` der [neuesten Version](https://github.com/OkamiOps/OkTally/releases/latest) laden.
2. Öffnen und **OkTally** nach Programme ziehen.
3. Öffnen. Die App ist von Apple notarisiert, macOS fragt nur nach, ob du die Datei aus dem Internet öffnen möchtest. (Bis 0.13 blockiert macOS den ersten Start: **Systemeinstellungen → Datenschutz & Sicherheit → Dennoch öffnen**.)

Ab 0.14 war das die letzte Installation von Hand: OkTally sucht stündlich nach einer neuen Version, lädt sie im Hintergrund, prüft die Signatur und startet neu, sobald keines seiner Fenster offen ist. Abschalten unter **Settings → Update automatically**.

### Aus dem Quellcode

Benötigt Xcode Command Line Tools mit Swift 6.2+ (das Manifest verlangt `swift-tools-version: 6.2`).

```bash
git clone https://github.com/OkamiOps/OkTally.git
cd OkTally
bash Scripts/build_app.sh    # baut .build/OkTally.app
```

> **Empfohlen:** ein selbstsigniertes Zertifikat namens `OkTally Dev` anlegen (Schlüsselbundverwaltung → Zertifikatsassistent), sonst invalidieren Ad-hoc-Signaturen bei jedem Build die Keychain-ACLs.

## Erste Schritte

1. OkTally in der Menüleiste anklicken. Es listet die Konten, die auf deinem Mac schon angemeldet sind: Ein Klick verbindet sie.
2. Die anderen unter **Accounts → Add account** hinzufügen, per Browser-Anmeldung oder API-Key.
3. Konten in deine Reihenfolge ziehen, wo immer sie erscheinen.
4. In **Island and bar** wählen, was sichtbar bleibt.
5. In **Settings** die Warnungen wählen und die zwei Marken ziehen, die sagen, was „wenig" heißt.

## Entwicklung

```bash
swift test    # 1000 Unit-Tests
```

Jeder Provider ist ein Plugin hinter einem einzigen `UsageProvider`-Protokoll und normalisiert in ein `QuotaShape`-Modell, damit die UI nie einen Anbieter als Sonderfall behandeln muss. Designdokumente liegen in `docs/superpowers/`.

## Datenschutz

Alles läuft lokal auf deinem Mac.

- OAuth-Tokens und API-Keys liegen im **macOS-Schlüsselbund**, nie im Klartext.
- Die Nutzungshistorie liegt in einer lokalen **SQLite**-Datenbank (Kontingente 30 Tage vollständig, danach ein Wert pro Tag; Token-Tagessummen dauerhaft).
- Mit **Show quotas to agents** schreibt OkTally je eine Skill-Datei für Claude Code und Codex. Abschalten löscht sie.
- Tokens von Claude Code, OpenCode und Devin kommen aus Dateien, **die schon auf deinem Rechner sind**. Nichts wird hochgeladen.
- Die einzige Zugangsinformation, die OkTally außerhalb seiner eigenen Schlüsselbund-Einträge schreibt, ist die **Cursor-CLI-Session**: Sie wird an Ort und Stelle erneuert (in den Schlüsselbund-Einträgen der CLI oder in `~/.cursor/auth.json`), damit sie nicht abläuft. Sie wird nie gelöscht und nur an Cursor gesendet.
- Keine Telemetrie, keine Analytics, keine externen Server.

## Lizenz

[MIT](LICENSE) © OkamiOps

Die Provider-Logos stammen aus [lobe-icons](https://github.com/lobehub/lobe-icons) (MIT). Die Marken gehören ihren Inhabern und zeigen hier nur, wessen Kontingent es ist. Die Lizenzen aller mitgelieferten Teile stehen in [THIRD_PARTY_LICENSES.txt](THIRD_PARTY_LICENSES.txt).
