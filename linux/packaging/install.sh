#!/usr/bin/env bash
# Installs MovieDex for the current user. --uninstall removes it again.
# Settings and downloads are never touched.
set -euo pipefail
data="${XDG_DATA_HOME:-$HOME/.local/share}"
app="$data/moviedex-app"
# Named after the application ID so the desktop matches window and icon.
entry="$data/applications/com.example.moviedex.desktop"

if [[ "${1:-}" == --uninstall ]]; then
  rm -rf "$app" "$entry"
  echo "MovieDex removed."
  exit
fi

source=$(cd "$(dirname "$0")" && pwd)
[[ "$source" != "$app" ]] || { echo "Already installed." >&2; exit 1; }
rm -rf "$app"
mkdir -p "$app" "$data/applications"
cp -r "$source/." "$app"
cat > "$entry" <<EOF
[Desktop Entry]
Type=Application
Name=MovieDex
Comment=Discover and watch movies and shows
Exec="$app/moviedex"
Icon=$app/moviedex.png
Terminal=false
Categories=AudioVideo;Video;Player;
StartupWMClass=com.example.moviedex
EOF
echo "MovieDex installed. Start it from your app menu."
