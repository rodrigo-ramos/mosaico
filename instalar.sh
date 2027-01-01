#!/bin/bash
# Compila Mosaico en este Mac y lo instala en Aplicaciones.
set -euo pipefail
cd "$(dirname "$0")"

if [ "$(uname)" != "Darwin" ]; then echo "Esto solo funciona en un Mac."; exit 1; fi

if ! xcode-select -p >/dev/null 2>&1; then
    echo "Faltan las herramientas de Apple. Pulsa «Instalar» en la ventana que aparece."
    echo "Son gratis. Espera aquí: la instalación seguirá sola cuando terminen."
    xcode-select --install >/dev/null 2>&1 || true
    until xcode-select -p >/dev/null 2>&1; do sleep 5; done
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
app="$work/Mosaico.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Recursos/Info.plist "$app/Contents/Info.plist"
cp Recursos/Mosaico.icns "$app/Contents/Resources/Mosaico.icns"
cp -R Recursos/*.lproj "$app/Contents/Resources/"

echo "Compilando…"
if ! xcrun swiftc -swift-version 5 -O -parse-as-library -module-name Mosaico \
    -target "$(uname -m)-apple-macos13.0" \
    Core/*.swift App/*.swift -o "$app/Contents/MacOS/Mosaico" >"$work/log.txt" 2>&1; then
    grep -E -A3 'error' "$work/log.txt" | head -60 || true
    echo
    echo "No se pudo compilar. Copia el texto de arriba y pégaselo a Claude."
    exit 1
fi
xattr -cr "$app"
codesign --force --sign - "$app" 2>/dev/null

dest="/Applications"
[ -w "$dest" ] || dest="$HOME/Applications"
mkdir -p "$dest"
pkill -x Mosaico 2>/dev/null && sleep 1 || true
rm -rf "$dest/Mosaico.app"
cp -R "$app" "$dest/Mosaico.app"

# Cada compilación cambia la firma: se borra el permiso anterior, que ya no serviría.
tccutil reset Accessibility com.rodrigoramos.mosaico >/dev/null 2>&1 || true
open "$dest/Mosaico.app"

echo "Listo. Mosaico está en $dest."
echo "Activa Mosaico en Ajustes del Sistema > Privacidad y seguridad > Accesibilidad."
echo "Después abre el panel con Control + Opción + M, o con su icono en la barra de menús."
