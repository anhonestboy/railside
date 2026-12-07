#!/bin/zsh
# Installs an example status plugin for Railside and schedules it with launchd.
#
#   curl -fsSL https://raw.githubusercontent.com/anhonestboy/railside/main/examples/plugins/install.sh | zsh -s -- disk-space
#   zsh examples/plugins/install.sh disk-space        # from a clone
#   zsh examples/plugins/install.sh --list
#   zsh examples/plugins/install.sh --uninstall disk-space
#
# What it does, nothing more:
#   1. copies manifest.json and run.sh to ~/Library/Application Support/Railside/Plugins/<name>/
#      (an existing run.sh is kept, so your settings survive a reinstall; --force replaces it)
#   2. writes ~/Library/LaunchAgents/dev.railside.plugin.<name>.plist, which runs run.sh at login
#      and then every N seconds (the "# railside-interval:" line of run.sh)
#   3. loads it with launchctl, so the first status shows up within seconds
set -euo pipefail

RAW=https://raw.githubusercontent.com/anhonestboy/railside/main/examples/plugins
EXAMPLES=(disk-space time-machine homebrew github-actions website-uptime lightroom-backups)
ROOT=${RAILSIDE_PLUGINS_DIR:-$HOME/Library/Application Support/Railside/Plugins}
AGENTS=$HOME/Library/LaunchAgents
LOGS=$HOME/Library/Logs/Railside
HERE=${0:A:h}

usage() { print "usage: install.sh <name> [--force] [--no-schedule] | --uninstall <name> | --list"; exit 2 }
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
force=0 schedule=1
for flag; do
  case $flag in
    --force) force=1 ;;
    --no-schedule) schedule=0 ;;
    *) usage ;;
  esac
done
(( ${EXAMPLES[(Ie)$name]} )) || { print "Unknown example: $name. Examples: ${(j:, :)EXAMPLES}"; exit 2 }

dest=$ROOT/$name
mkdir -p "$dest" "$LOGS"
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

if (( schedule )); then
  interval=$(awk '/^# railside-interval:/ { print $3; exit }' "$dest/run.sh")
  label=dev.railside.plugin.$name
  plist=$AGENTS/$label.plist
  mkdir -p "$AGENTS"
  cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key>
  <array><string>/bin/zsh</string><string>$dest/run.sh</string></array>
  <key>StartInterval</key><integer>${interval:-3600}</integer>
  <key>RunAtLoad</key><true/>
  <key>LowPriorityIO</key><true/>
  <key>ProcessType</key><string>Background</string>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key><string>/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>${RAILSIDE_PLUGINS_DIR:+
    <key>RAILSIDE_PLUGINS_DIR</key><string>$RAILSIDE_PLUGINS_DIR</string>}
  </dict>
  <key>StandardOutPath</key><string>$LOGS/plugin-$name.log</string>
  <key>StandardErrorPath</key><string>$LOGS/plugin-$name.log</string>
</dict>
</plist>
PLIST
  launchctl bootout gui/$UID/$label 2>/dev/null || true
  launchctl bootstrap gui/$UID "$plist"
  print "✓ Runs every $(( ${interval:-3600} / 60 )) min (${plist/#$HOME/~})"
fi

if grep -q '^# ---- Settings' "$dest/run.sh"; then
  print "→ Settings are at the top of ${dest/#$HOME/~}/run.sh"
fi
