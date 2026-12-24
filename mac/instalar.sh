#!/bin/sh
# Compila Don Arturo y lo instala en ~/Applications. La app lee index.html de esta carpeta:
# con un `git pull` se actualiza sola. Si el pull cambia la app en sí, se recompila sola también.
set -e
cd "$(dirname "$0")/.."
REPO=$(pwd -P)
APP="$HOME/Applications/Don Arturo.app"
FUENTES="mac ios/DonArturo/Notion.swift"

# Tras un pull: si no ha cambiado nada de la app, no hay nada que compilar
if [ "$1" = "--tras-pull" ] && git diff --quiet ORIG_HEAD HEAD -- $FUENTES; then exit 0; fi

if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Falta Xcode o sus herramientas. Ejecuta: xcode-select --install"; exit 1
fi

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
NUEVA="$TMP/Don Arturo.app"
mkdir -p "$NUEVA/Contents/MacOS" "$NUEVA/Contents/Resources"

echo "Compilando…"
xcrun swiftc -O -swift-version 5 -parse-as-library -target "$(uname -m)-apple-macos14.0" \
  mac/DonArturoMac.swift ios/DonArturo/Notion.swift -o "$NUEVA/Contents/MacOS/DonArturo"

I="$TMP/icono.iconset"; mkdir "$I"
for t in 16 32 128 256 512; do
  sips -z $t $t mac/icono.png --out "$I/icon_${t}x${t}.png" >/dev/null
  sips -z $((t * 2)) $((t * 2)) mac/icono.png --out "$I/icon_${t}x${t}@2x.png" >/dev/null
done
iconutil -c icns "$I" -o "$NUEVA/Contents/Resources/icono.icns"

P="$NUEVA/Contents/Info.plist"
plutil -create xml1 "$P"
plutil -insert CFBundleExecutable -string DonArturo "$P"
plutil -insert CFBundleIdentifier -string com.aaronespinosa.donarturo.mac "$P"
plutil -insert CFBundleName -string "Don Arturo" "$P"
plutil -insert CFBundlePackageType -string APPL "$P"
plutil -insert CFBundleShortVersionString -string 1.0 "$P"
plutil -insert CFBundleVersion -string "$(date +%Y%m%d%H%M)" "$P"
plutil -insert CFBundleIconFile -string icono "$P"
plutil -insert LSMinimumSystemVersion -string 14.0 "$P"
plutil -insert NSHighResolutionCapable -bool true "$P"
plutil -insert RutaRepo -string "$REPO" "$P"

# Con tu firma de Xcode, el llavero no vuelve a pedir permiso cada vez que se recompila
FIRMA=$(security find-identity -v -p codesigning 2>/dev/null | awk '/Apple Development/{print $2; exit}')
codesign --force --sign "${FIRMA:--}" "$NUEVA" 2>/dev/null || codesign --force --sign - "$NUEVA"

mkdir -p "$HOME/Applications"
rm -rf "$APP"; mv "$NUEVA" "$APP"

# Tras cada pull, comprueba si hay que recompilar (no toca un hook que ya tuvieras)
H="$(git rev-parse --git-path hooks)/post-merge"
if [ ! -e "$H" ]; then
  mkdir -p "$(dirname "$H")"
  printf '#!/bin/sh\n# Don Arturo\nexec sh "$(git rev-parse --show-toplevel)/mac/instalar.sh" --tras-pull\n' > "$H"; chmod +x "$H"
fi

if [ "$1" = "--tras-pull" ]; then
  echo "Don Arturo recompilado. Ciérralo y ábrelo para usar la versión nueva."
else
  echo "Instalado en $APP"; open "$APP"
fi
