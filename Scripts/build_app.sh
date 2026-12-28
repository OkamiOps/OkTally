#!/bin/bash
# Scripts/build_app.sh — monta e assina .build/OkTally.app.
# OKTALLY_IDENTITY escolhe o certificado; as releases usam o Developer ID (ver release.sh).
set -euo pipefail
# Os pacotes são públicos: sem isto o SwiftPM consulta o Keychain e pode parar num diálogo.
swift build --disable-keychain -c release
APP_NAME="OkTally"
BUILD_DIR=".build/release"
APP_BUNDLE=".build/${APP_NAME}.app"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"
cp "$BUILD_DIR/$APP_NAME" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp Resources/Info.plist "$APP_BUNDLE/Contents/Info.plist"
# Ícone da marca: sem isto o app aparece sem logo no Launchpad e no Finder.
cp Resources/AppIcon.icns "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
cp LICENSE THIRD_PARTY_LICENSES.txt "$APP_BUNDLE/Contents/Resources/"
# Bundle de recursos do SPM (traduções em en.lproj, símbolo da barra de menu). O
# acessor gerado pelo SwiftPM procuraria por ele na RAIZ do .app, que é exatamente onde
# o codesign recusa qualquer coisa ("unsealed contents present in the bundle root"). Por
# isso ele vai para Contents/Resources e quem o encontra é `AppResources`. Sem esta cópia
# o app só funcionava porque o acessor tem um fallback para o caminho absoluto de .build
# desta máquina: copiar o .app para outro lugar (ou apagar o .build) derrubava o app no
# primeiro texto traduzido.
cp -R "$BUILD_DIR/${APP_NAME}_${APP_NAME}.bundle" "$APP_BUNDLE/Contents/Resources/${APP_NAME}_${APP_NAME}.bundle"
# O comando `oktally`, que mostra as cotas a agentes e scripts. Em Helpers e não em MacOS: o
# disco não diferencia maiúsculas, e ele seria o próprio OkTally.
mkdir -p "$APP_BUNDLE/Contents/Helpers"
cp "$BUILD_DIR/oktally-quotas" "$APP_BUNDLE/Contents/Helpers/oktally"
# Sparkle (atualização automática): o SwiftPM liga o app contra o framework mas não o põe no
# bundle. Os XPCServices dele só servem a apps em sandbox, e este não é.
SPARKLE="$APP_BUNDLE/Contents/Frameworks/Sparkle.framework"
mkdir -p "$APP_BUNDLE/Contents/Frameworks"
ditto "$BUILD_DIR/Sparkle.framework" "$SPARKLE"
rm -rf "$SPARKLE/XPCServices" "$SPARKLE/Versions/B/XPCServices"
install_name_tool -add_rpath "@executable_path/../Frameworks" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
# Ad-hoc signatures change identity every build, which invalidates Keychain ACLs and
# forces relogin (Claude/Codex/SuperGrok/API keys) after each update. Prefer a stable
# identity: a local self-signed "OkTally Dev" first, then a real Apple Development
# certificate (present whenever the machine has an Apple Developer account set up).
IDENTITY="${OKTALLY_IDENTITY:-}"
for CANDIDATE in "OkTally Dev" "Apple Development"; do
  [ -z "$IDENTITY" ] || break
  if security find-identity -v -p codesigning 2>/dev/null | grep -q "$CANDIDATE"; then
    IDENTITY="$CANDIDATE"
  fi
done
if [ -n "$IDENTITY" ]; then
  bash Scripts/sign_app.sh "$APP_BUNDLE" "$IDENTITY"
  echo "Signed with stable identity '$IDENTITY'."
else
  bash Scripts/sign_app.sh "$APP_BUNDLE" -
  cat <<'EOF'
WARNING: ad-hoc signature — Keychain logins will NOT survive rebuilds.
Create a stable identity once with:
  1. Keychain Access > Certificate Assistant > Create a Certificate…
     Name: "OkTally Dev", Identity Type: Self-Signed Root, Certificate Type: Code Signing
  2. Re-run this script.
EOF
fi
echo "Built $APP_BUNDLE"
