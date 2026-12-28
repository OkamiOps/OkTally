#!/bin/bash
# Scripts/notarize.sh — manda um .app ou .dmg assinado com Developer ID para a Apple conferir e
# cola a aprovação nele. Com ela o macOS abre o app direto, até sem internet.
# Uso: bash Scripts/notarize.sh <app ou dmg>
#
# A credencial é um perfil do notarytool no Keychain deste Mac, criado uma vez com
# `xcrun notarytool store-credentials`. NOTARY_PROFILE troca o nome dele, e
# NOTARY_KEYCHAIN o Keychain em que ele está.
set -euo pipefail
FILE="$1"
CREDENTIALS=(--keychain-profile "${NOTARY_PROFILE:-okamiuni-notary}" ${NOTARY_KEYCHAIN:+--keychain "$NOTARY_KEYCHAIN"})

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
UPLOAD="$FILE"
if [ -d "$FILE" ]; then
  UPLOAD="$WORK/$(basename "$FILE").zip"
  ditto -c -k --keepParent "$FILE" "$UPLOAD"
fi

echo "Notarizando $(basename "$FILE")… (a Apple costuma levar alguns minutos)"
xcrun notarytool submit "$UPLOAD" "${CREDENTIALS[@]}" --wait --output-format json > "$WORK/result.json" \
  || { cat "$WORK/result.json"; echo "ERRO: o envio para a Apple falhou" >&2; exit 1; }
field() { plutil -extract "$1" raw -o - "$WORK/result.json"; }
if [ "$(field status)" != "Accepted" ]; then
  xcrun notarytool log "$(field id)" "${CREDENTIALS[@]}" || true
  echo "ERRO: a Apple recusou $(basename "$FILE") ($(field status))" >&2
  exit 1
fi

xcrun stapler staple -q "$FILE"
xcrun stapler validate -q "$FILE"
echo "Notarizado: $(basename "$FILE")"
