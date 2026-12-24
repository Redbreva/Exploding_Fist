#!/bin/zsh
# Builds Exploding Fist.app (Swift) and packages it for a GitHub release:
#   ~/Developer/Builds/ExplodingFist/dist/ExplodingFist-v<version>-macOS-arm64.dmg, .zip and SHA256SUMS-v<version>.txt
# Both downloads hold the app and its PDF user guide, built here from docs/guide/.
# Usage: ./package_release.sh 1.3
set -euo pipefail

cd "$(dirname "$0")"
VERSION="${1:-1.3}"
NAME="ExplodingFist-v${VERSION}-macOS-arm64"
BUILD_DIR="${EXPLODING_FIST_BUILD_DIR:-$HOME/Developer/Builds/ExplodingFist}"
DIST="$BUILD_DIR/dist"
APP="$BUILD_DIR/Exploding Fist.app"

./bundle_app.sh

if command -v wordcraft-cli >/dev/null 2>&1 || [[ -x "$HOME/.local/bin/wordcraft-cli" ]]; then
    python3 docs/guide/build_guide.py
else
    python3 docs/guide/build_ci_pdf.py
fi
GUIDE="ExplodingFist_UserGuide.pdf"

mkdir -p "$DIST"
rm -f "$DIST/${NAME}.zip" "$DIST/${NAME}.dmg" "$DIST/SHA256SUMS-v${VERSION}.txt"

STAGE="$(mktemp -d)"
mkdir -p "$STAGE/$NAME"
ditto --norsrc --noextattr "$APP" "$STAGE/$NAME/Exploding Fist.app"
cp "$GUIDE" "$STAGE/$NAME/"
(cd "$STAGE" && ditto -c -k --norsrc --noextattr --keepParent "$NAME" "$DIST/${NAME}.zip")
ln -s /Applications "$STAGE/$NAME/Applications"
hdiutil create -volname "Exploding Fist ${VERSION}" -srcfolder "$STAGE/$NAME" -ov -format UDZO -fs HFS+ "$DIST/${NAME}.dmg" >/dev/null
rm -rf "$STAGE"

(cd "$DIST" && shasum -a 256 "${NAME}.dmg" "${NAME}.zip" > "SHA256SUMS-v${VERSION}.txt")
ls -l "$DIST"
cat "$DIST/SHA256SUMS-v${VERSION}.txt"
