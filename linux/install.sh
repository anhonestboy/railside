#!/bin/sh
# Installs Railside for Linux: the `railside` CLI and the Quickshell panel. Runs from a checkout
# (builds the CLI) or from a release archive (uses its prebuilt CLI; see linux/get.sh).
#
#   linux/install.sh                    install everything (per user, no sudo)
#   linux/install.sh --binary PATH      use an already built railside-cli instead of building
#   linux/install.sh --uninstall        remove what this script installed (settings are kept)
#
# Installs:
#   ~/.local/bin/railside                          the CLI (the panel reads `railside watch`)
#   ~/.local/share/railside/linux/quickshell       the panel   → qs -p ~/.local/share/railside/linux/quickshell
#   ~/.local/share/railside/Resources              translations and icon used by the panel
#   ~/.local/share/fonts/MaterialSymbolsRounded…   icon font, only if it's missing
# Settings, notes and plugin permissions live in ~/.config/railside and ~/.local/share/Railside
# and are never touched.
set -eu

REPO=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
DATA=${XDG_DATA_HOME:-$HOME/.local/share}
BIN_DIR=${RAILSIDE_BIN_DIR:-$HOME/.local/bin}
SHARE=$DATA/railside
PANEL=$SHARE/linux/quickshell
FONT_URL="https://raw.githubusercontent.com/google/material-design-icons/master/variablefont/MaterialSymbolsRounded%5BFILL%2CGRAD%2Copsz%2Cwght%5D.ttf"
SWIFT_IMAGE=docker.io/library/swift:6.1

say() { printf '%s\n' "$*"; }
warn() { printf '! %s\n' "$*" >&2; }
die() { printf '✗ %s\n' "$*" >&2; exit 1; }
has() { command -v "$1" >/dev/null 2>&1; }

[ "$(uname -s)" = Linux ] || die "this installer is for Linux (on macOS use the DMG or Homebrew)"

if [ "${1:-}" = "--uninstall" ]; then
    if has qs; then qs kill -p "$PANEL" >/dev/null 2>&1 || true; fi
    rm -f "$BIN_DIR/railside"
    rm -rf "$SHARE"
    say "✓ Removed $BIN_DIR/railside and $SHARE"
    say "  Kept your settings: ~/.config/railside and ~/.local/share/Railside"
    exit 0
fi

BINARY=
if [ "${1:-}" = "--binary" ]; then
    BINARY=${2:-}
    [ -x "$BINARY" ] || die "--binary needs the path of an executable railside-cli"
elif [ -n "${1:-}" ]; then
    die "unknown option $1 (see the top of this script)"
elif [ -x "$REPO/railside" ] && [ -f "$REPO/railside" ]; then
    BINARY=$REPO/railside   # release archive: prebuilt
fi

# Version shown in Settings: the archive's VERSION, or the checkout's latest tag.
VERSION=$(cat "$REPO/VERSION" 2>/dev/null || git -C "$REPO" describe --tags --always 2>/dev/null || echo dev)
VERSION=${VERSION#v}

# --- Requirements ----------------------------------------------------------------------------
has qs || has quickshell || warn "Quickshell is missing: the panel needs it (Fedora: sudo dnf install quickshell; Arch: quickshell)"
has wl-paste || warn "wl-clipboard is missing: the Clipboard section needs wl-paste/wl-copy"
[ -x /bin/zsh ] || warn "zsh is missing: plugins are zsh scripts (Fedora: sudo dnf install zsh; Debian/Ubuntu: sudo apt install zsh)"
[ -n "${WAYLAND_DISPLAY:-}" ] || warn "not in a Wayland session: the panel needs a compositor with layer-shell (Hyprland, Sway, KDE…)"

# --- Build the CLI ---------------------------------------------------------------------------
swift_is_6() {
    has swift || return 1
    major=$(swift --version 2>/dev/null | sed -n 's/.*Swift version \([0-9][0-9]*\)\..*/\1/p' | head -n1)
    [ -n "$major" ] && [ "$major" -ge 6 ]
}

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT INT TERM

if [ -z "$BINARY" ]; then
    if swift_is_6; then
        say "→ Building railside with $(swift --version 2>/dev/null | head -n1)"
        # Build in a copy: SwiftPM rewrites Package.resolved on Linux.
        mkdir -p "$TMP/src"
        (cd "$REPO" && tar --exclude=./.build --exclude=./dist -cf - .) | (cd "$TMP/src" && tar -xf -)
        (cd "$TMP/src" && swift build -c release --product railside-cli --static-swift-stdlib \
            --scratch-path "$REPO/.build/linux-install") >&2
        BINARY=$REPO/.build/linux-install/release/railside-cli
    else
        ENGINE=
        if has podman; then ENGINE=podman; elif has docker; then ENGINE=docker; fi
        [ -n "$ENGINE" ] || die "Swift 6 isn't installed and neither is podman or docker. Install Swift (https://swift.org/install, or: sudo dnf install swift-lang) and run this again."
        say "→ Building railside in a $ENGINE container ($SWIFT_IMAGE, first run downloads ~3 GB)"
        mkdir -p "$TMP/out"
        "$ENGINE" run --rm -v "$REPO:/src:ro,Z" -v "$TMP/out:/out:Z" -v railside-build-cache:/build "$SWIFT_IMAGE" \
            bash -c 'mkdir -p /work && cp -a /src/. /work/ && rm -rf /work/.build && cd /work \
                && swift build -c release --product railside-cli --static-swift-stdlib --scratch-path /build \
                && cp /build/release/railside-cli /out/railside-cli' >&2
        BINARY=$TMP/out/railside-cli
    fi
fi
[ -x "$BINARY" ] || die "the build didn't produce railside-cli"

# --- Install ---------------------------------------------------------------------------------
mkdir -p "$BIN_DIR"
install -m 755 "$BINARY" "$BIN_DIR/railside"
"$BIN_DIR/railside" --help >/dev/null 2>&1 || die "$BIN_DIR/railside doesn't run on this system (the prebuilt one needs glibc 2.35+ and libcurl; or build from source: git clone https://github.com/anhonestboy/railside && railside/linux/install.sh)"

# The panel finds ../../Resources relative to itself, so keep the repo's layout.
rm -rf "$SHARE.new"
mkdir -p "$SHARE.new/linux" "$SHARE.new/Resources"
cp -R "$REPO/linux/quickshell" "$SHARE.new/linux/quickshell"
cp -R "$REPO/Resources/it.lproj" "$SHARE.new/Resources/"
cp "$REPO/Resources/AppIcon-1024.png" "$SHARE.new/Resources/"
printf '%s\n' "$VERSION" > "$SHARE.new/VERSION"
rm -rf "$SHARE"
mv "$SHARE.new" "$SHARE"

# Icons: Material Symbols Rounded (Apache 2.0), unless it's already installed.
if has fc-list && ! fc-list 2>/dev/null | grep -q "Material Symbols Rounded"; then
    if has curl; then
        mkdir -p "$DATA/fonts"
        if curl -fsSL --max-time 120 -o "$DATA/fonts/MaterialSymbolsRounded.ttf" "$FONT_URL"; then
            has fc-cache && fc-cache -f "$DATA/fonts" >/dev/null 2>&1 || true
            say "✓ Icon font installed in $DATA/fonts"
        else
            rm -f "$DATA/fonts/MaterialSymbolsRounded.ttf"
            warn "couldn't download the icon font: icons fall back to plain characters"
        fi
    else
        warn "curl is missing: couldn't install the icon font"
    fi
fi

case ":$PATH:" in *":$BIN_DIR:"*) ;; *) warn "$BIN_DIR isn't on your PATH (the panel finds it anyway)";; esac

# Restart the panel if it's running, so the new files are used.
RUNNING=no
if has qs && qs ipc -p "$PANEL" call railside status >/dev/null 2>&1; then
    qs kill -p "$PANEL" >/dev/null 2>&1 || true
    sleep 1
    qs -p "$PANEL" -d -n >/dev/null 2>&1 && RUNNING=yes
fi

cat <<EOF

✓ Railside $VERSION installed
  CLI    $BIN_DIR/railside   (try: railside health)
  Panel  $PANEL
$( [ "$RUNNING" = yes ] && echo "  The running panel was restarted." )

Start the panel:   qs -p $PANEL -d -n
Stop it:           qs kill -p $PANEL
Update:            run the installer again

Hyprland (hyprland.lua), start at login and keys:
  hl.on("hyprland.start", function() hl.exec_cmd("qs -p $PANEL -d -n") end)
  local rs = "qs ipc -p $PANEL call railside "
  hl.bind("SUPER + ALT + N", hl.dsp.exec_cmd(rs .. "toggleModule health"), { description = "Railside" })
  hl.bind("SUPER + ALT + B", hl.dsp.exec_cmd(rs .. "toggle"), { description = "Railside: show/hide rail" })

Hyprland (hyprland.conf):
  exec-once = qs -p $PANEL -d -n
  bind = SUPER ALT, N, exec, qs ipc -p $PANEL call railside toggleModule health
  bind = SUPER ALT, B, exec, qs ipc -p $PANEL call railside toggle
EOF
