#!/usr/bin/env bash
# One command to ship a version:
#
#   scripts/release.sh 0.1.2
#
# 1. checks: on main, clean tree, CHANGELOG has a "## [0.1.2]" section, tests pass
# 2. tags v0.1.2 and waits for the release workflow (zip, dmg, signed Sparkle appcast)
# 3. bumps Formula/railside.rb in the tap through a pull request (opened with your gh account,
#    so the tap's CI runs and builds the bottles)
# 4. when the bottles are green, publishes them with the tap's "brew pr-pull" workflow
#
# Needs: gh (logged in), SSH access to GitHub.
set -euo pipefail

VERSION="${1:?usage: scripts/release.sh X.Y.Z}"
REPO="anhonestboy/railside"
TAP="anhonestboy/homebrew-tap"
die() { echo "✗ $*" >&2; exit 1; }
step() { echo; echo "▸ $*"; }

cd "$(dirname "$0")/.."
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "version must look like 1.2.3"
[[ "$(git branch --show-current)" == "main" ]] || die "release from main"
[[ -z "$(git status --porcelain)" ]] || die "commit or stash your changes first"
grep -q "^## \[$VERSION\]" CHANGELOG.md || die "add a '## [$VERSION]' section to CHANGELOG.md"
git rev-parse "v$VERSION" >/dev/null 2>&1 && die "tag v$VERSION already exists"

step "Tests"
swift test 2>&1 | tail -1
python3 scripts/check-l10n.py it

step "Tag v$VERSION"
git push -q origin main
git tag -a "v$VERSION" -m "Railside $VERSION"
git push -q origin "v$VERSION"

step "Release workflow (zip, dmg, appcast)"
sleep 15
RUN=$(gh run list -R "$REPO" --workflow release.yml --branch "v$VERSION" --limit 1 --json databaseId --jq '.[0].databaseId')
gh run watch "$RUN" -R "$REPO" --exit-status --interval 20 >/dev/null || die "release workflow failed: gh run view $RUN -R $REPO --log-failed"
gh release view "v$VERSION" -R "$REPO" --json assets --jq '.assets[].name' | sed 's/^/  /'

step "Bump the tap formula"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
git clone -q "git@github.com:$TAP.git" "$WORK/tap"
SHA=$(curl -fsSL "https://github.com/$REPO/archive/refs/tags/v$VERSION.tar.gz" | shasum -a 256 | cut -d' ' -f1)
cd "$WORK/tap"
git checkout -q -b "railside-$VERSION"
# New source url + sha256; drop the old bottle block (pr-pull writes the new one).
sed -i '' -E "s#archive/refs/tags/v[0-9.]+\.tar\.gz#archive/refs/tags/v$VERSION.tar.gz#; s#^  sha256 \"[0-9a-f]{64}\"#  sha256 \"$SHA\"#" Formula/railside.rb
perl -0pi -e 's/\n  bottle do\n.*?\n  end\n//s' Formula/railside.rb
git -c commit.gpgsign=false commit -qam "railside $VERSION"
git push -q -u origin "railside-$VERSION"
PR_URL=$(gh pr create -R "$TAP" --head "railside-$VERSION" --base main --title "railside $VERSION" \
  --body "Bump to [Railside $VERSION](https://github.com/$REPO/releases/tag/v$VERSION). Opened by scripts/release.sh.")
PR="${PR_URL##*/}"
echo "  $PR_URL"

step "Bottles (tap CI)"
sleep 20
gh pr checks "$PR" -R "$TAP" --watch --interval 30 >/dev/null || die "bottle build failed: $PR_URL"

step "Publish bottles"
gh workflow run publish.yml -R "$TAP" -f pull_request="$PR"
sleep 15
RUN=$(gh run list -R "$TAP" --workflow publish.yml --limit 1 --json databaseId --jq '.[0].databaseId')
gh run watch "$RUN" -R "$TAP" --exit-status --interval 15 >/dev/null || die "pr-pull failed: gh run view $RUN -R $TAP --log-failed"

echo
echo "✓ Railside $VERSION is out:"
echo "  https://github.com/$REPO/releases/tag/v$VERSION"
echo "  brew upgrade $TAP/railside   (DMG users get it through Sparkle)"
