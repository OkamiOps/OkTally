#!/bin/bash
# Scripts/sign_app.sh — assina um .app de dentro para fora.
# Uso: bash Scripts/sign_app.sh <app> <identidade>   ("-" = ad-hoc)
set -euo pipefail
APP="$1"
IDENTITY="$2"

# O Developer ID é o das versões distribuídas, e a notarização exige os dois.
FLAGS=()
[[ "$IDENTITY" == "Developer ID"* ]] && FLAGS=(--options runtime --timestamp)
sign() {
  codesign --force ${FLAGS[@]+"${FLAGS[@]}"} --sign "$IDENTITY" "$@" 2>&1 | { grep -v "replacing existing signature" || true; }
}

# O Sparkle chega assinado por quem o publica; dentro do app tudo tem que ser do mesmo time.
# Sem --deep, que assinaria os executáveis dele fora de ordem.
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
sign "$SPARKLE/Versions/B/Autoupdate"
sign "$SPARKLE/Versions/B/Updater.app"
sign "$SPARKLE"
sign --identifier com.oktally.app.command "$APP/Contents/Helpers/oktally"
sign "$APP"

# O requisito padrão cita o certificado que assinou, e o Keychain guarda esse requisito em
# cada login: uma versão assinada com outro certificado, mesmo deste time, não leria nada do
# que o app gravou. Este vale para o time inteiro. Ver KeychainAccessUpgrade.swift.
TEAM="$(codesign -dv "$APP" 2>&1 | sed -n 's/^TeamIdentifier=//p')"
if [[ "$TEAM" =~ ^[A-Z0-9]{10}$ ]]; then
  BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist")"
  sign -r="designated => identifier \"$BUNDLE_ID\" and anchor apple generic and certificate leaf[subject.OU] = \"$TEAM\"" "$APP"
fi

codesign --verify --deep --strict "$APP"
