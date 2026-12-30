#!/bin/bash
set -euo pipefail
umask 077

fail() { echo "$*" >&2; exit 1; }
[[ $# == 0 ]] || fail "Usage: ./install.sh"
[[ $EUID != 0 && $HOME == /* ]] || fail "Run as your macOS login user without sudo."
[[ $(uname -sm) == 'Darwin arm64' ]] || fail "Run in a native Apple silicon macOS terminal."

label=local.nodither
domain="gui/$EUID"
app="$HOME/Library/Application Support/NoDither"
plist="$HOME/Library/LaunchAgents/$label.plist"
binary="$app/nodither"
manifest="$app/.install-manifest"
log="$app/nodither.log"

for path in "$binary" "$plist" "$manifest"; do
    [[ ! -e $path && ! -L $path ]] || fail "Refusing to overwrite $path"
done
[[ ! -L $app && ! -L $log && ( ! -e $log || -f $log ) ]] || fail "Unsafe install or log path."
if launchctl print "$domain/$label" >/dev/null 2>&1; then
    fail "$label is already loaded."
fi

mkdir -p "$app" "$(dirname "$plist")"
stage=$(mktemp -d "$app/.build.XXXXXX")
cleanup() {
    # Roll back only links created by this invocation.
    if [[ $installed == no ]]; then
        for path in "$binary" "$plist" "$manifest"; do
            if [[ "$stage/${path##*/}" -ef "$path" ]]; then rm -f "$path"; fi
        done
    fi
    rm -rf "$stage"
}
installed=no
trap cleanup EXIT
trap 'exit 1' INT TERM HUP

xcrun swiftc -O "$(dirname "$0")/nodither.swift" -o "$stage/nodither"
job="$stage/$label.plist"
plutil -create xml1 "$job"
plutil -insert Label -string "$label" "$job"
plutil -insert ProgramArguments -array "$job"
plutil -insert ProgramArguments.0 -string "$binary" "$job"
plutil -insert RunAtLoad -bool true "$job"
plutil -insert KeepAlive -bool true "$job"
plutil -insert ProcessType -string Background "$job"
plutil -insert StandardErrorPath -string "$log" "$job"
plutil -lint -s "$job"

ln "$stage/nodither" "$binary"
ln "$job" "$plist"
shasum -a 256 "$binary" "$plist" > "$stage/.install-manifest"
ln "$stage/.install-manifest" "$manifest"
launchctl bootstrap "$domain" "$plist"
installed=yes
echo "Loaded $label. Check status with \"$binary\" --status"
