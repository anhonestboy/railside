#!/bin/zsh
# Capture One: is every catalog backed up? Counts both Capture One's own catalog backups and a
# copy of the catalog made by another tool (Carbon Copy Cloner, ChronoSync, rsync…).

# ---- Settings ------------------------------------------------------------------------------
CATALOG_DIRS=("$HOME/Pictures")   # where your .cocatalog files live, e.g. ("/Volumes/Catalogues")
MIRRORS=()                        # folders where a tool copies your catalogs, e.g. ("/Volumes/Backup/Catalogues")
MAX_DAYS=8                        # a Capture One backup older than this → orange
BACKUP_DIR="$HOME/Library/Application Support/Capture One/Backups"   # Capture One's default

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

now=$(date +%s)
days() { print $(( (now - $1) / 86400 )) }

missing=()
catalogs=()
for dir in $CATALOG_DIRS; do
  if [[ ! -d $dir ]]; then missing+=($dir); continue; fi
  catalogs+=(${(f)"$(find "$dir" -maxdepth 4 -type d -name '*.cocatalog' -prune 2>/dev/null)"})
done
if (( ${#missing} )); then
  report --state error --summary "Catalog disk not connected" \
    --error "Not found: ${(j:, :)missing}" --fix "Connect the disk with your catalogs"
  exit 0
fi
if (( ! ${#catalogs} )); then
  report --state warning --summary "No catalogs found" \
    --warning "No .cocatalog in ${(j:, :)CATALOG_DIRS}" --fix "Set CATALOG_DIRS at the top of ${0:A}"
  exit 0
fi

state=ok unsafe=0 args=()
for catalog in $catalogs; do
  name=${catalog:t:r}
  db=$catalog/$name.cocatalogdb
  [[ -f $db ]] || continue
  edited=$(stat -f %m "$db")

  # Capture One's own backup: Backups/<catalog>/<date time>/<catalog>.cocatalogdb
  backups=("$BACKUP_DIR/$name"/*/*.cocatalogdb(N.om[1]))
  backed=${backups:+$(stat -f %m "${backups[1]}")}

  # A copy made by another tool keeps the original modification date: same date = up to date.
  copy=""
  for mirror in $MIRRORS; do
    copy=$(find "$mirror" -maxdepth 5 -path "*/$name.cocatalog/$name.cocatalogdb" -print -quit 2>/dev/null)
    [[ -n $copy ]] && break
  done
  copied=${copy:+$(stat -f %m "$copy")}

  parts=()
  [[ -n $backed ]] && parts+=("Capture One backup $(days $backed) d ago") || parts+=("no Capture One backup")
  if [[ -n $copied ]]; then
    if (( copied >= edited - 120 )); then parts+=("copy up to date"); else parts+=("copy $(days $copied) d behind"); fi
  fi
  args+=(--item "$name=${(j: · :)parts}")

  if [[ -n $copied ]] && (( copied >= edited - 120 )); then continue; fi           # safe: current copy
  if [[ -n $backed ]] && (( $(days $backed) <= MAX_DAYS )); then continue; fi    # safe: recent backup
  (( unsafe++ ))
  if [[ -z $backed && -z $copied ]]; then
    state=error
    args+=(--error "$name has never been backed up" \
           --fix "Capture One → Settings → General → Catalog → Backup: every week")
  else
    [[ $state == ok ]] && state=warning
    args+=(--warning "$name: last backup is older than $MAX_DAYS days")
  fi
done

if (( unsafe )); then summary="$unsafe of ${#catalogs} catalogs not backed up recently"
else summary="All ${#catalogs} catalogs backed up"; fi
report --state $state --summary "$summary" $args
