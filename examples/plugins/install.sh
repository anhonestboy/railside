#!/bin/zsh
# Installs an example status plugin for Railside.
#
#   curl -fsSL https://raw.githubusercontent.com/anhonestboy/railside/main/examples/plugins/install.sh | zsh -s -- disk-space
#   zsh examples/plugins/install.sh disk-space        # from a clone
#   zsh examples/plugins/install.sh --list
#   zsh examples/plugins/install.sh --uninstall disk-space
#
# It only copies manifest.json and run.sh to ~/Library/Application Support/Railside/Plugins/<name>/
# (an existing run.sh is kept, so your settings survive a reinstall; --force replaces it).
# Railside then runs run.sh on the schedule in manifest.json, after asking you once.
set -euo pipefail

RAW=https://raw.githubusercontent.com/anhonestboy/railside/main/examples/plugins
EXAMPLES=(disk-space time-machine homebrew github-actions website-uptime lightroom-backups capture-one-backups)
ROOT=${RAILSIDE_PLUGINS_DIR:-$HOME/Library/Application Support/Railside/Plugins}
AGENTS=$HOME/Library/LaunchAgents
HERE=${0:A:h}

usage() { print "usage: install.sh <name> [--force] | --uninstall <name> | --list"; exit 2 }
(( $# )) || usage

case $1 in
  --list)
    print "Examples: ${(j:, :)EXAMPLES}"
    print "Installed: ${(j:, :)${(f)"$(ls "$ROOT" 2>/dev/null)"}}"
    exit 0 ;;
  --uninstall)
    name=${2:-}; [[ $name =~ '^[a-z0-9_-]+$' ]] || usage
    launchctl bootout gui/$UID/dev.railside.plugin.$name 2>/dev/null || true
    rm -f "$AGENTS/dev.railside.plugin.$name.plist"
    rm -rf "$ROOT/$name"
    print "✓ Removed $name"
    exit 0 ;;
esac

name=$1; shift
force=0
for flag; do
  case $flag in
    --force) force=1 ;;
    *) usage ;;
  esac
done
(( ${EXAMPLES[(Ie)$name]} )) || { print "Unknown example: $name. Examples: ${(j:, :)EXAMPLES}"; exit 2 }

dest=$ROOT/$name
mkdir -p "$dest"
fetch() { # file → dest, from the clone if there is one, else from GitHub
  local file=$1 target=$dest/$1
  if [[ $file == run.sh && -f $target && $force == 0 ]]; then
    print "  keeping your run.sh (use --force to replace it)"
    return
  fi
  if [[ -f $HERE/$name/$file ]]; then cp "$HERE/$name/$file" "$target"
  else curl -fsSL "$RAW/$name/$file" -o "$target"; fi
}
fetch manifest.json
fetch run.sh
chmod +x "$dest/run.sh"
print "✓ Installed $name in ${dest/#$HOME/~}"

# Versions before 0.2.1 scheduled examples with a LaunchAgent: Railside runs them now.
legacy=$AGENTS/dev.railside.plugin.$name.plist
if [[ -f $legacy ]]; then
  launchctl bootout gui/$UID/dev.railside.plugin.$name 2>/dev/null || true
  rm -f "$legacy"
fi
every=$(awk -F'"every_minutes": *' 'NF > 1 { split($2, a, /[},]/); print a[1]; exit }' "$dest/manifest.json")
print "→ In Railside, open the new ring and allow it to run${every:+ every $every min}."
if grep -q '^# ---- Settings' "$dest/run.sh"; then
  print "→ Settings are at the top of ${dest/#$HOME/~}/run.sh"
fi
