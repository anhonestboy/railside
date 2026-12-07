#!/bin/zsh
# railside-interval: 3600
# Time Machine: when the last backup finished, and a warning when it's been too long
# (stale_after_hours in manifest.json). `run.sh --backup` starts a backup now.

# ---- Railside plumbing (same in every example) -------------------------------------------
ID=${0:A:h:t}                                    # plugin id = this folder's name
railside_cli() {                                 # the CLI of the running app, so versions match
  [[ -n ${RAILSIDE:-} ]] && { print -r -- $RAILSIDE; return }
  local app=$(ps -axo comm= | grep -m1 '/Contents/MacOS/Railside$')
  [[ -n $app ]] && { print -r -- ${app:h:h}/Helpers/railside; return }
  command -v railside || print -r -- /Applications/Railside.app/Contents/Helpers/railside
}
RS=$(railside_cli)
report() { "$RS" status "$ID" --quiet "$@" }
# -----------------------------------------------------------------------------------------

destinations=$(tmutil destinationinfo 2>&1)
if [[ $destinations == *"No destinations configured"* ]]; then
  report --state warning --summary "Time Machine isn't set up" \
    --warning "No backup disk" --fix "System Settings → General → Time Machine → Add Backup Disk"
  exit 0
fi
disk=$(print -r -- $destinations | awk -F' *: *' '/^Name/ { print $2; exit }')

if [[ ${1:-} == --backup ]]; then
  tmutil startbackup --auto 2>/dev/null
  sleep 5
fi

phase() { tmutil status 2>/dev/null | awk -F' = ' -v key="$1" '$1 ~ key { gsub(/[;"]/, "", $2); print $2; exit }' }
if [[ $(phase Running) == 1 ]]; then
  percent=$(phase Percent)
  report --state running --summary "Backing up to ${disk:-the backup disk}…" ${percent:+--progress $percent}
  exit 0
fi

# Last backup: the newest snapshot folder is named like 2026-12-07-103000.backup.
latest=$(tmutil latestbackup 2>/dev/null)
if [[ -z $latest ]]; then
  report --state warning --summary "Can't read the last backup" --item "Disk=${disk:-?}" \
    --warning "${disk:-The backup disk} isn't connected, or Time Machine is busy" \
    --fix "Connect the disk; if it's always connected, give Full Disk Access to /bin/zsh"
  exit 0
fi
stamp=${${latest:t}%.*}                                   # 2026-12-07-103000
when=$(date -j -f "%Y-%m-%d-%H%M%S" "$stamp" "+%Y-%m-%dT%H:%M:%S%z" 2>/dev/null)
report --state ok --summary "Backed up to ${disk:-the backup disk}" \
  ${when:+--finished $when} --item "Disk=${disk:-?}" --item "Latest=${latest:t}"
