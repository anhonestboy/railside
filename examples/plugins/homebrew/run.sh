#!/bin/zsh
# railside-interval: 21600
# Homebrew: how many formulae and apps have updates. `run.sh --upgrade` upgrades everything
# (the "Upgrade all" button), showing progress in Railside while it runs.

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

BREW=$(command -v brew || print /opt/homebrew/bin/brew)
export HOMEBREW_NO_ENV_HINTS=1

if [[ ${1:-} == --upgrade ]]; then
  report --state running --summary "Upgrading…"
  if ! output=$("$BREW" upgrade 2>&1); then
    report --state error --summary "brew upgrade failed" \
      --error "$(print -r -- $output | grep -i -m1 error || print 'brew upgrade exited with an error')" \
      --fix "Run brew upgrade in a terminal to see the details"
    exit 1
  fi
fi

report --state running --summary "Checking for updates…"
"$BREW" update --quiet >/dev/null 2>&1
formulae=(${(f)"$("$BREW" outdated --formula --quiet 2>/dev/null)"})
casks=(${(f)"$("$BREW" outdated --cask --quiet 2>/dev/null)"})
total=$(( ${#formulae} + ${#casks} ))

args=(--item "Formulae=${#formulae} to update" --item "Apps=${#casks} to update")
(( ${#formulae} )) && args+=(--item "Some formulae=${(j:, :)formulae[1,8]}")
(( ${#casks} )) && args+=(--item "Some apps=${(j:, :)casks[1,8]}")

if (( total == 0 )); then
  report --state ok --summary "Everything is up to date" $args
else
  report --state ok --summary "$total updates available" $args
fi
