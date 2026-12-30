#!/bin/bash
set -euo pipefail

fail() { echo "$*" >&2; exit 1; }
[[ $# == 0 ]] || fail "Usage: ./uninstall.sh"
[[ $EUID != 0 && $HOME == /* ]] || fail "Run as your macOS login user without sudo."

label=local.nodither
app="$HOME/Library/Application Support/NoDither"
plist="$HOME/Library/LaunchAgents/$label.plist"
binary="$app/nodither"
manifest="$app/.install-manifest"

[[ ! -L $app ]] || fail "Refusing to follow an installation symlink."
for path in "$manifest" "$binary" "$plist"; do
    [[ -f $path && ! -L $path ]] || fail "Missing or unmanaged file: $path"
done
# Compare the known paths only. Never take a path to remove from the manifest.
if ! shasum -a 256 "$binary" "$plist" | cmp -s - "$manifest"; then
    fail "Installed files have changed. Nothing was removed."
fi

if launchctl print "gui/$EUID/$label" >/dev/null 2>&1; then
    launchctl bootout "gui/$EUID/$label"
fi
rm "$plist" "$binary" "$manifest"
rmdir "$app" 2>/dev/null || true
echo "Removed $label. Any logs and other files were preserved."
