#!/bin/sh
# Instala Kairo para el usuario actual (sin root): ~/.local/share/kairo
set -e
DIR="$(cd "$(dirname "$0")" && pwd)"
DEST="$HOME/.local/share/kairo"
mkdir -p "$DEST" "$HOME/.local/bin" "$HOME/.local/share/applications" "$HOME/.local/share/icons/hicolor/256x256/apps"
cp -r "$DIR"/kairo "$DIR"/lib "$DIR"/data "$DEST"/
ln -sf "$DEST/kairo" "$HOME/.local/bin/kairo"
cp "$DIR/kairo.png" "$HOME/.local/share/icons/hicolor/256x256/apps/kairo.png"
sed "s|^Exec=.*|Exec=$DEST/kairo|" "$DIR/kairo.desktop" > "$HOME/.local/share/applications/kairo.desktop"
if [ "$1" = "--inicio" ]; then
  mkdir -p "$HOME/.config/autostart"
  sed "s|^Exec=.*|Exec=$DEST/kairo --minimized|" "$DIR/kairo.desktop" > "$HOME/.config/autostart/kairo.desktop"
fi
echo "Kairo instalado. Búscalo en el menú de aplicaciones."
echo "Para que arranque al iniciar sesión: ./instalar.sh --inicio"
echo "Herramientas opcionales: playerctl (música), wl-clipboard o xclip (portapapeles), pulseaudio-utils (volumen)."
