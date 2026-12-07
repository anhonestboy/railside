#!/bin/zsh
# railside-interval: 900
# Disk space: free space on your Mac and on every external disk, and an alarm when a disk you
# rely on (backup drive, photo archive) isn't connected.

# ---- Settings ------------------------------------------------------------------------------
WARN_BELOW=15          # % free → orange
ERROR_BELOW=5          # % free → red
REQUIRED=()            # disks that must be connected, e.g. REQUIRED=("Photos" "Backup")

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

human() { # KB → "1.2 TB"
  awk -v k=$1 'BEGIN { split("KB MB GB TB PB", u); i = 1; while (k >= 1000 && i < 5) { k /= 1000; i++ }
                       printf (k < 10 ? "%.1f %s" : "%.0f %s"), k, u[i] }'
}

args=() state=ok worst=100 worst_name="" mounted=()
df -Pk | tail -n +2 | while read -r fs blocks used avail cap mount; do
  [[ $mount == / || $mount == /Volumes/* ]] || continue
  [[ $fs == map* || $fs == devfs ]] && continue
  (( blocks > 0 )) || continue
  if [[ $mount == / ]]; then
    name=$(diskutil info / 2>/dev/null | awk -F': *' '/Volume Name/ { print $2; exit }')
    name=${name:-Mac}
  else
    name=${mount#/Volumes/}
  fi
  mounted+=($name)
  free=$(( avail * 100 / blocks ))
  args+=(--item "$name=$(human $avail) free of $(human $blocks) ($free%)")
  if (( free < worst )); then worst=$free worst_name=$name; fi
  if (( free < ERROR_BELOW )); then
    state=error
    args+=(--error "$name is almost full: $free% free" --fix "Free some space or move files to another disk")
  elif (( free < WARN_BELOW )); then
    [[ $state == ok ]] && state=warning
    args+=(--warning "$name is getting full: $free% free")
  fi
done

for disk in $REQUIRED; do
  if (( ! ${mounted[(Ie)$disk]} )); then
    state=error
    args+=(--error "$disk isn't connected" --fix "Connect the disk (and turn it on, if it has a power switch)")
  fi
done

report --state $state --summary "Lowest: $worst_name, $worst% free" $args
