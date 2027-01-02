#!/usr/bin/env bash
# Builds the Linux release and packs it with an installer.
# --shorebird also publishes the build as a Shorebird release.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ -f env.json ]] || { echo "env.json is missing, see README.md" >&2; exit 1; }

version=$(sed -n 's/^version: *\([^+ ]*\).*/\1/p' pubspec.yaml)
if [[ "${1:-}" == --shorebird ]]; then
  shorebird release linux --flutter-version=3.50.1 --dart-define-from-file=env.json
else
  flutter build linux --release --dart-define-from-file=env.json
fi

bundle=$(ls -d build/linux/*/release/bundle)
name="MovieDex-$version-linux-$(uname -m)"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
cp -r "$bundle" "$stage/$name"
cp assets/images/icon.png "$stage/$name/moviedex.png"
install -m 755 linux/packaging/install.sh "$stage/$name/install.sh"
tar -C "$stage" -czf "build/linux/$name.tar.gz" "$name"
echo "Created build/linux/$name.tar.gz"
