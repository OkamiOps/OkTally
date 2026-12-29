#!/bin/bash
# Scripts/release.sh — corta uma release a partir deste Mac.
#
#   bash Scripts/release.sh 0.14.0-beta             ensaio: testa, constrói, notariza e confere
#   bash Scripts/release.sh 0.14.0-beta --publish   o mesmo, e publica no GitHub
#
# Publicar é atualizar: todo OkTally instalado lê o appcast.xml da release "latest" e se troca
# por ela em minutos. Por isso ela só sai de um Mac com o Developer ID do time, o perfil
# do notarytool (ver notarize.sh) e a chave do Sparkle no Keychain. Uma release feita por outro
# caminho fica sem appcast.xml, e ninguém se atualiza até a próxima.
set -euo pipefail
cd "$(dirname "$0")/.."

# Num Mac sem ninguém na tela, as chaves ficam fora do Keychain de login, que abriria diálogos:
# este arquivo diz onde (SIGNING_KEYCHAIN, SIGNING_KEYCHAIN_PASSWORD_FILE, NOTARY_PROFILE,
# NOTARY_KEYCHAIN, SPARKLE_KEY_FILE). Sem ele vale o Keychain de login.
RELEASE_ENV="${OKTALLY_RELEASE_ENV:-$HOME/.config/oktally-release/env}"
if [ -f "$RELEASE_ENV" ]; then set -a; . "$RELEASE_ENV"; set +a; fi
if [ -n "${SIGNING_KEYCHAIN:-}" ]; then
  security unlock-keychain -p "$(cat "$SIGNING_KEYCHAIN_PASSWORD_FILE")" "$SIGNING_KEYCHAIN"
  # Fora da lista de busca, o macOS não acha o certificado intermediário e recusa o do time.
  # Outros programas reescrevem essa lista; aqui ela só ganha o que falta.
  if ! security list-keychains -d user | grep -qF "\"$SIGNING_KEYCHAIN\""; then
    LISTED=()
    while IFS= read -r keychain; do LISTED+=("$keychain"); done < <(security list-keychains -d user | sed -E 's/^ *"(.*)"$/\1/')
    security list-keychains -d user -s ${LISTED[@]+"${LISTED[@]}"} "$SIGNING_KEYCHAIN"
  fi
fi

VERSION="${1:?uso: bash Scripts/release.sh <versão, ex.: 0.14.0-beta> [--publish]}"
MODE="${2:-}"
REPO="OkamiOps/OkTally"
TEAM="7U9S5DB9K9"
export OKTALLY_IDENTITY="Developer ID Application"
OUT=".build/release-$VERSION"
APP=".build/OkTally.app"

fail() { echo "ERRO: $*" >&2; exit 1; }
plist() { /usr/libexec/PlistBuddy -c "Print :$1" Resources/Info.plist; }
published_build() {
  curl -fsSL "$(plist SUFeedURL)" 2>/dev/null | sed -n 's:.*<sparkle\:version>\([0-9.]*\)</.*:\1:p'
}

[ -z "$MODE" ] || [ "$MODE" = "--publish" ] || fail "opção desconhecida: $MODE"

# O que derruba a release sai antes de gastar tempo construindo.
SHORT="$(plist CFBundleShortVersionString)"
BUILD="$(plist CFBundleVersion)"
[ "$SHORT" = "${VERSION%%-*}" ] || fail "Resources/Info.plist está em $SHORT, não em ${VERSION%%-*}"
LIVE="$(published_build || true)"
[ -z "$LIVE" ] || [ "$BUILD" -gt "$LIVE" ] \
  || fail "CFBundleVersion ($BUILD) precisa passar do publicado ($LIVE): é por ele que o app sabe que há versão nova"
security find-identity -v -p codesigning | grep -q "$OKTALLY_IDENTITY" || fail "este Mac não tem o certificado $OKTALLY_IDENTITY"
rm -rf "$OUT" && mkdir -p "$OUT"
awk -v ver="$VERSION" '
  $0 ~ "^## \\[" ver "\\]" { on = 1; next }
  on && /^## \[/ { exit }
  on { print }
' CHANGELOG.md > "$OUT/notes.md"
[ -s "$OUT/notes.md" ] || fail "CHANGELOG.md não tem a seção [$VERSION]"
if [ "$MODE" = "--publish" ]; then
  [ -z "$(git status --porcelain --untracked-files=no)" ] || fail "há mudanças sem commit"
  git fetch --quiet origin master
  [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/master)" ] || fail "HEAD não é o origin/master"
fi

swift build --disable-keychain --build-tests
swift test --disable-keychain --skip-build --parallel

# O app é notarizado antes do .dmg: a cópia que alguém arrasta para Aplicativos leva a própria
# aprovação e abre sem internet.
bash Scripts/build_app.sh
bash Scripts/notarize.sh "$APP"
bash Scripts/make_dmg.sh --no-build
codesign --sign "$OKTALLY_IDENTITY" --timestamp ".build/OkTally-$SHORT.dmg"
bash Scripts/notarize.sh ".build/OkTally-$SHORT.dmg"
mv ".build/OkTally-$SHORT.dmg" "$OUT/"
(cd "$OUT" && shasum -a 256 "OkTally-$SHORT.dmg" > "OkTally-$SHORT.dmg.sha256")
bash Scripts/make_update.sh "$APP" "$OUT" \
  "https://github.com/$REPO/releases/download/v$VERSION" "https://github.com/$REPO/releases/tag/v$VERSION"

# Confere o que saiu do .zip, que é o que os OkTally instalados vão abrir.
CHECK="$(mktemp -d)"
trap 'rm -rf "$CHECK"' EXIT
ditto -x -k "$OUT/OkTally-$SHORT.zip" "$CHECK"
codesign --verify --deep --strict "$CHECK/OkTally.app"
codesign --verify -R="anchor apple generic and certificate leaf[subject.OU] = \"$TEAM\"" "$CHECK/OkTally.app" \
  || fail "o app não saiu assinado pelo time $TEAM: quem atualizasse perderia os logins"
spctl --assess --type execute "$CHECK/OkTally.app" || fail "o macOS bloquearia o app"
spctl --assess --type open --context context:primary-signature "$OUT/OkTally-$SHORT.dmg" || fail "o macOS bloquearia o .dmg"
"$CHECK/OkTally.app/Contents/Helpers/oktally" --help > /dev/null || fail "o comando oktally não roda"

# Só esta fica no disco: as anteriores estão no GitHub. Apaga depois das conferências, para uma
# release que falhe não levar a última boa.
find .build -maxdepth 1 \( -name 'release-[0-9]*' -o -name 'OkTally-*.dmg' \) ! -name "release-$VERSION" -exec rm -rf {} +

if [ "$MODE" != "--publish" ]; then
  echo "Ensaio ok, nada foi publicado. Arquivos em $OUT"
  exit 0
fi

# `gh` sobe os arquivos num rascunho e só então publica: o feed nunca aponta para o vazio.
gh release create "v$VERSION" "$OUT/OkTally-$SHORT.dmg" "$OUT/OkTally-$SHORT.dmg.sha256" \
  "$OUT/OkTally-$SHORT.zip" "$OUT/appcast.xml" \
  --repo "$REPO" --target "$(git rev-parse HEAD)" --title "OkTally $VERSION" \
  --notes-file "$OUT/notes.md" --latest

for _ in $(seq 1 12); do
  [ "$(published_build || true)" = "$BUILD" ] && { echo "No ar: os OkTally instalados já veem a $VERSION"; exit 0; }
  sleep 5
done
fail "a release saiu, mas $(plist SUFeedURL) ainda não mostra o build $BUILD"
