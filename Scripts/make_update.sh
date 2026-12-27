#!/bin/bash
# Scripts/make_update.sh — transforma um .app assinado numa atualização: o .zip que os
# OkTally instalados baixam e o feed (appcast.xml) que o anuncia, os dois assinados.
# Uso: bash Scripts/make_update.sh <app> <pasta de saída> <URL da pasta de download> <URL das notas>
set -euo pipefail
APP="$1"
OUT="$2"
DOWNLOAD_URL="$3"
NOTES_URL="$4"
cd "$(dirname "$0")/.."

# O Keychain libera a chave por ferramenta, e a cópia que publica o okamiuni já foi
# autorizada. Sem ela vale a do pacote, e o macOS pergunta uma vez ("Sempre Permitir").
if [ -z "${SIGN_UPDATE:-}" ]; then
  SIGN_UPDATE="$HOME/Library/Caches/okamiuni-release/SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update"
  [ -x "$SIGN_UPDATE" ] || SIGN_UPDATE="$PWD/.build/artifacts/sparkle/Sparkle/bin/sign_update"
fi
# SPARKLE_KEY_FILE troca a chave do Keychain por uma de arquivo (ensaios).
sign_update() { "$SIGN_UPDATE" ${SPARKLE_KEY_FILE:+--ed-key-file "$SPARKLE_KEY_FILE"} "$@"; }

plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$APP/Contents/Info.plist"; }
VERSION="$(plist CFBundleShortVersionString)"
mkdir -p "$OUT"
ZIP="$OUT/OkTally-$VERSION.zip"
FEED="$OUT/appcast.xml"
rm -f "$ZIP" "$FEED"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
# Fora do texto do feed: lá dentro uma falha passaria em branco.
SIGNATURE="$(sign_update -p "$ZIP")"
LENGTH="$(stat -f%z "$ZIP")"

cat > "$FEED" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>OkTally</title>
    <sparkle:bundleIdentifier>$(plist CFBundleIdentifier)</sparkle:bundleIdentifier>
    <item>
      <title>$VERSION</title>
      <pubDate>$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')</pubDate>
      <sparkle:version>$(plist CFBundleVersion)</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$(plist LSMinimumSystemVersion)</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>$NOTES_URL</sparkle:fullReleaseNotesLink>
      <enclosure url="$DOWNLOAD_URL/OkTally-$VERSION.zip" length="$LENGTH" type="application/octet-stream" sparkle:edSignature="$SIGNATURE"/>
    </item>
  </channel>
</rss>
XML
# Assinar o feed escreve a assinatura dentro dele: qualquer edição depois disto o invalida.
sign_update "$FEED" > /dev/null
sign_update --verify "$FEED"
echo "Created $ZIP and $FEED"
