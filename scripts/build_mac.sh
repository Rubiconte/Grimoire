#!/bin/sh
# Construit « Grimoire.app » puis Grimoire-<version>-mac-<arch>.dmg dans dist/ (à lancer sur un Mac).
# Pas de signature Apple : signature « ad hoc » seulement (obligatoire sur les Mac Apple Silicon).
set -eu
cd "$(dirname "$0")/.."
VERSION=$(sed -n 's/^version = "\(.*\)"/\1/p' pyproject.toml)
ARCH=$(uname -m)
[ -n "$VERSION" ] || { echo "Version introuvable dans pyproject.toml"; exit 1; }

python3 -m pip install -q -e ".[dev]" pyinstaller pillow
QT_QPA_PLATFORM=offscreen python3 -m pytest -q
rm -rf build dist
python3 -m PyInstaller --noconfirm --windowed --onedir --noupx --name Grimoire --icon assets/grimoire.ico \
  --osx-bundle-identifier app.bworkshop.grimoire \
  --paths src --add-data "data:data" --collect-submodules bworkgrimoire \
  --collect-all PySide6.QtWebEngineWidgets --collect-all PySide6.QtWebChannel \
  main.py

APP="dist/Grimoire.app"
PLIST="$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleVersion string $VERSION" "$PLIST" 2>/dev/null \
  || /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $VERSION" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :LSMinimumSystemVersion string 11.0" "$PLIST" 2>/dev/null || true
codesign --force --deep --sign - "$APP"
codesign --verify --deep "$APP"
# Contrôle : le moteur web de Qt est bien embarqué (sinon l'appli ne s'ouvre pas).
find "$APP" -name "QtWebEngineCore.framework" -maxdepth 6 | grep -q . || { echo "QtWebEngineCore absent de l'appli"; exit 1; }

# Démarrage : l'application doit toujours tourner après 20 s (bibliothèque manquante, plantage…).
"$APP/Contents/MacOS/Grimoire" &
pid=$!
sleep 20
kill -0 "$pid" 2>/dev/null || { echo "Grimoire s'est arrêté au démarrage"; exit 1; }
kill "$pid"
wait "$pid" 2>/dev/null || true

DMG="dist/Grimoire-$VERSION-mac-$ARCH.dmg"
STAGE=$(mktemp -d)
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Grimoire" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
rm -rf "$STAGE"
shasum -a 256 "$DMG"
echo "Fini : $DMG"
