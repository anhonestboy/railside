#!/bin/zsh
# railside-interval: 600
# GitHub Actions: the latest workflow run of each repository, red as soon as one fails.
# Needs the GitHub CLI, logged in: brew install gh && gh auth login

# ---- Settings ------------------------------------------------------------------------------
REPOS=("owner/repo")   # e.g. REPOS=("anhonestboy/railside" "me/website")
BRANCH=""              # only runs on this branch (empty = any branch)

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

GH=$(command -v gh || print /opt/homebrew/bin/gh)
if [[ ! -x $GH ]] || ! "$GH" auth status >/dev/null 2>&1; then
  report --state error --summary "GitHub CLI not ready" \
    --error "gh is missing or not logged in" --fix "In a terminal: brew install gh && gh auth login"
  exit 1
fi
if [[ $REPOS == "owner/repo" ]]; then
  report --state warning --summary "Not configured" \
    --warning "No repositories to watch" --fix "Edit REPOS at the top of ${0:A}"
  exit 0
fi

state=ok failed=0 running=0 args=()
for repo in $REPOS; do
  line=$("$GH" run list -R "$repo" -L 1 ${BRANCH:+--branch $BRANCH} \
    --json status,conclusion,workflowName,headBranch,displayTitle \
    --jq '.[0] | [.status, (.conclusion // ""), .workflowName, .headBranch, .displayTitle] | join("\t")' 2>/dev/null)
  if [[ -z $line ]]; then
    args+=(--warning "$repo: no runs, or no access")
    [[ $state == ok ]] && state=warning
    continue
  fi
  IFS=$'\t' read -r run_status conclusion workflow branch title <<< "$line"
  if [[ $run_status != completed ]]; then
    (( running++ )); args+=(--item "$repo=⏳ $workflow on $branch")
    [[ $state == ok ]] && state=running
  elif [[ $conclusion == success || $conclusion == skipped ]]; then
    args+=(--item "$repo=✓ $workflow on $branch")
  else
    (( failed++ )); state=error
    args+=(--item "$repo=✗ $workflow on $branch")
    args+=(--error "$repo: $workflow $conclusion on $branch — $title" --fix "gh run view -R $repo --log-failed")
  fi
done

if (( failed )); then summary="$failed of ${#REPOS} failing"
elif (( running )); then summary="$running running"
else summary="All ${#REPOS} green"; fi
report --state $state --summary "$summary" $args
