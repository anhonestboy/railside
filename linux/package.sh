#!/bin/sh
# Builds the Linux release archive for this machine's architecture (run it in a swift:6.1 container;
# the release workflow does it on x86_64 and aarch64):
#
#   linux/package.sh 0.4.0   →   dist/railside-linux-<arch>.tar.gz and .tar.gz.sha256
#
# The archive holds a `railside/` folder: the CLI (Swift stdlib linked in; needs glibc ≥ 2.35 and
# libcurl), the panel, its resources and linux/install.sh, which installs from it without building.
set -eu

VERSION=${1:?usage: linux/package.sh X.Y.Z}
cd "$(dirname "$0")/.."
ARCH=$(uname -m)

swift build -c release --product railside-cli --static-swift-stdlib
BIN=$(swift build -c release --show-bin-path)/railside-cli

OUT=dist/railside
rm -rf "$OUT"
mkdir -p "$OUT/linux" "$OUT/Resources"
install -m 755 "$BIN" "$OUT/railside"
strip "$OUT/railside" 2>/dev/null || true
cp linux/install.sh "$OUT/linux/"
cp -R linux/quickshell "$OUT/linux/quickshell"
cp -R Resources/it.lproj "$OUT/Resources/"
cp Resources/AppIcon-1024.png "$OUT/Resources/"
cp LICENSE "$OUT/"
printf '%s\n' "$VERSION" > "$OUT/VERSION"

"$OUT/railside" --help >/dev/null

NAME=railside-linux-$ARCH.tar.gz
tar -C dist -czf "dist/$NAME" railside
(cd dist && sha256sum "$NAME" > "$NAME.sha256")
echo "dist/$NAME ($(du -h "dist/$NAME" | cut -f1)), Railside $VERSION for $ARCH"
