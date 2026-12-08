#!/bin/sh
# Installs (or updates) Railside for Linux from the latest GitHub release, per user, no sudo:
#
#   curl -fsSL https://raw.githubusercontent.com/anhonestboy/railside/main/linux/get.sh | sh
#   curl -fsSL https://raw.githubusercontent.com/anhonestboy/railside/main/linux/get.sh | sh -s -- --uninstall
#
# Downloads railside-linux-<arch>.tar.gz, checks its sha256 and runs its linux/install.sh.
# RAILSIDE_VERSION=0.4.0 installs that release instead of the latest.
set -eu

die() { printf '✗ %s\n' "$*" >&2; exit 1; }
command -v curl >/dev/null 2>&1 || die "curl is missing"
[ "$(uname -s)" = Linux ] || die "this installer is for Linux (on macOS: brew install anhonestboy/tap/railside)"

case "$(uname -m)" in
    x86_64 | amd64) ARCH=x86_64 ;;
    aarch64 | arm64) ARCH=aarch64 ;;
    *) die "no prebuilt Railside for $(uname -m): build it from source (git clone https://github.com/anhonestboy/railside && railside/linux/install.sh)" ;;
esac

if [ -n "${RAILSIDE_RELEASE_URL:-}" ]; then
    URL=$RAILSIDE_RELEASE_URL
elif [ -n "${RAILSIDE_VERSION:-}" ]; then
    URL=https://github.com/anhonestboy/railside/releases/download/v${RAILSIDE_VERSION#v}
else
    URL=https://github.com/anhonestboy/railside/releases/latest/download
fi
NAME=railside-linux-$ARCH.tar.gz

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT INT TERM

echo "→ Downloading $NAME"
curl -fsSL --retry 2 -o "$TMP/$NAME" "$URL/$NAME" || die "couldn't download $URL/$NAME"
curl -fsSL --retry 2 -o "$TMP/$NAME.sha256" "$URL/$NAME.sha256" || die "couldn't download the checksum"
expected=$(cut -d' ' -f1 "$TMP/$NAME.sha256")
if command -v sha256sum >/dev/null 2>&1; then actual=$(sha256sum "$TMP/$NAME" | cut -d' ' -f1)
else actual=$(shasum -a 256 "$TMP/$NAME" | cut -d' ' -f1); fi
[ -n "$expected" ] && [ "$expected" = "$actual" ] || die "checksum mismatch: the download is damaged, try again"

mkdir "$TMP/x"
tar -xzf "$TMP/$NAME" -C "$TMP/x"
[ -f "$TMP/x/railside/linux/install.sh" ] || die "unexpected archive layout"
sh "$TMP/x/railside/linux/install.sh" "$@"
