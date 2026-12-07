#!/bin/zsh
# railside-interval: 21600
# Lightroom Classic: when your catalog was last backed up, and how much space previews take.
# A catalog holds every edit, rating and collection: losing it costs far more than a disk.

# ---- Settings ------------------------------------------------------------------------------
CATALOG_DIR="$HOME/Pictures/Lightroom"   # the folder with your .lrcat file
BACKUP_DIR=""                            # empty = "$CATALOG_DIR/Backups" (Lightroom's default)
MAX_DAYS=8                               # older backup → orange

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

size() { du -sk "$1" 2>/dev/null | awk '{ k = $1; split("KB MB GB TB", u); i = 1
  while (k >= 1000 && i < 4) { k /= 1000; i++ } printf (k < 10 ? "%.1f %s" : "%.0f %s"), k, u[i] }' }

catalogs=("$CATALOG_DIR"/*.lrcat(N))
if (( ! ${#catalogs} )); then
  report --state warning --summary "No catalog found" \
    --warning "No .lrcat file in $CATALOG_DIR" --fix "Set CATALOG_DIR at the top of ${0:A}"
  exit 0
fi
catalog=${catalogs[1]}
args=(--item "Catalog=${catalog:t} · $(size $catalog)")
previews=("$CATALOG_DIR"/*Previews.lrdata(N))
(( ${#previews} )) && args+=(--item "Previews=$(size ${previews[1]})")

backups=${BACKUP_DIR:-$CATALOG_DIR/Backups}
# Newest backup: Lightroom writes Backups/<date time>/<catalog>.zip (older versions: .lrcat).
newest=("$backups"/**/*.(zip|lrcat)(N.om[1]))
if (( ! ${#newest} )); then
  report --state error --summary "Your catalog has never been backed up" $args \
    --error "No catalog backup in ${backups/#$HOME/~}" \
    --fix "Lightroom Classic → Catalog Settings → General → Back up catalog: Once a week, when exiting"
  exit 0
fi

modified=$(stat -f %m "${newest[1]}")
age_days=$(( ($(date +%s) - modified) / 86400 ))
args+=(--item "Last backup=$(date -r $modified '+%b %e, %H:%M') ($age_days days ago)")
if (( age_days > MAX_DAYS )); then
  report --state warning --summary "Last catalog backup $age_days days ago" $args \
    --warning "The catalog backup is $age_days days old" \
    --fix "Quit Lightroom Classic and choose Back Up when it asks"
else
  report --state ok --summary "Catalog backed up $age_days days ago" $args
fi
