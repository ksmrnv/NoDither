#!/bin/bash
# Build the real binary but never run it. /bin/launchctl is outside our PATH.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d /tmp/nodither.XXXXXX)
trap '/bin/rm -rf "$tmp"' EXIT
export HOME="$tmp/Test & <home>"
app="$HOME/Library/Application Support/NoDither"
plist="$HOME/Library/LaunchAgents/local.nodither.plist"
mkdir -p "$tmp/bin" "$app"
ln -s /bin/{ln,mkdir,rm,rmdir,cp} "$tmp/bin/"
cat > "$tmp/bin/launchctl" <<'MOCK'
#!/bin/bash
set -eu
case "$1" in
    print) [[ "$2" == "gui/$EUID/local.nodither" && -e "$HOME/active" ]] ;;
    bootstrap)
        [[ "$2" == "gui/$EUID" && "$3" == "$HOME/Library/LaunchAgents/local.nodither.plist" ]]
        [[ -z ${FAIL_BOOTSTRAP:-} ]] || exit 29
        touch "$HOME/active" ;;
    bootout) [[ "$2" == "gui/$EUID/local.nodither" ]]; rm "$HOME/active" ;;
    *) exit 99 ;;
esac
MOCK
chmod +x "$tmp/bin/launchctl"
export PATH="$tmp/bin:/usr/bin"
[[ $(command -v launchctl) == "$tmp/bin/launchctl" ]]

touch "$app/unmanaged" "$app/nodither.log"
if FAIL_BOOTSTRAP=1 /bin/bash ./install.sh; then exit 1; else [[ $? == 29 ]]; fi
[[ ! -e $app/nodither && ! -e $plist && ! -e $app/.install-manifest ]]

/bin/bash ./install.sh
[[ -x $app/nodither && -e $HOME/active && -f $app/.install-manifest ]]
[[ $(plutil -extract Label raw "$plist") == local.nodither ]]
[[ $(plutil -extract ProgramArguments.0 raw "$plist") == "$app/nodither" ]]
[[ $(plutil -extract StandardErrorPath raw "$plist") == "$app/nodither.log" ]]
[[ $(plutil -extract RunAtLoad raw "$plist") == true ]]
[[ $(plutil -extract KeepAlive raw "$plist") == true ]]
[[ $(plutil -extract ProcessType raw "$plist") == Background ]]

if /bin/bash ./install.sh 2>/dev/null; then exit 1; fi
cp "$plist" "$tmp/original"
echo >> "$plist"
if /bin/bash ./uninstall.sh 2>/dev/null; then exit 1; fi
[[ -e $HOME/active && -e $app/nodither && -e $plist ]]
cp "$tmp/original" "$plist"
/bin/bash ./uninstall.sh
[[ ! -e $HOME/active && ! -e $app/nodither && ! -e $plist && ! -e $app/.install-manifest ]]
[[ -f $app/unmanaged && -f $app/nodither.log ]]
touch "$app/nodither"
if /bin/bash ./uninstall.sh 2>/dev/null; then exit 1; fi
[[ -e $app/nodither ]]
echo "Installer smoke test passed."
