# Railside for Linux (beta)

A slim black rail on the right edge of the screen with live metric rings, like the macOS app.
Hover a ring for a tooltip; click it and the rail grows into a panel. Click the same ring, press
<kbd>Esc</kbd> or click anywhere outside to close it.

The rail shows one ring per *slot*. A slot is a section, or several sections linked together
(they share the ring and become tabs in the panel). The default layout, as on the Mac:

| Ring | Sections (tabs) | Shows |
|---|---|---|
| Health | System health · Dev servers & ports | score 0–100 by grade; the inner ring is dev-server RAM, badge = dev servers |
| CPU · RAM | Processes | CPU (outer) and RAM (inner); top apps by memory, search, sort, Stop |
| Sensors | Temperatures & sensors | hottest sensor (Asahi has no CPU sensor), fans, power, history |
| Apps | App launcher · Quick folders | running pinned apps / pinned apps |
| Shelf | Shelf · Clipboard · Notes · Tools | files on the shelf (out of 10); clipboard items as the second arc |

Each installed plugin adds a ring (its own symbol, tinted by state; the badge counts its issues).
Plugins linked into one ring in Settings → Sections share a combined ring: the worst state, the
errors summed.

### Plugins

Same plugins, same files and same rules as the Mac (`docs/plugins.md`). The CLI does the work
(`railside plugins --json`: evaluation, actions, targets, permission keys); the panel shows it:

- **Panel**: state, summary, last run and duration, progress, why it is stale or failing; Issues
  (with *How to fix*), Details, Actions (two columns; `confirm` actions ask *Confirm?* first,
  a running action shows *Running…*), a *Settings* button when the plugin has settings, the
  failure of the last action (with *Open log*), and the plugin's folder.
- **Permissions**: a `command` action, and a plugin's schedule, run only after *Allow and run*.
  The permission is keyed by the command, its arguments and a hash of the script, so editing
  `run.sh` asks again. Opening a URL, revealing a folder or opening a harmless file needs none.
- **Schedules** run when due (checked every 2 s while the panel runs), with `RAILSIDE=…` and the
  plugin's settings in the environment, the plugin folder as working directory and
  `~/.local/bin` on `PATH`. Output goes to the log file.
- **Notifications**: a plugin that turns red or goes stale sends one desktop notification (over
  D-Bus with `gdbus`; `notify-send` only without it). Clicking it opens the plugin. Set
  `RAILSIDE_QUIET=1` to turn them off.
- **Settings → Plugins**: installed plugins (folder, *Settings* form, show, *Remove* → Trash),
  the shared catalog (screenshot, *View code* before installing, *Install* / *Update*), *Add from
  folder…* (kdialog or zenity), *Write your own*, and *Revoke all* allowed commands.

Files: plugins in `~/.local/share/Railside/Plugins/<id>/` (`manifest.json`, `run.sh`,
`status.json`, `settings.json`); allowed commands in `~/.config/railside/plugin-permissions.json`,
last scheduled runs in `plugin-runs.json`, sent notifications in `plugin-alerts.json`; logs in
`~/.local/state/railside/logs/`.

**zsh.** Catalog plugins are zsh scripts (`#!/bin/zsh`). Fedora doesn't ship zsh, so until it is
installed they show *not an executable file: /bin/zsh* with a hint, and Settings → Plugins shows a
notice. Install it, then click the plugin's *Check now*:

```sh
sudo dnf install zsh
```

Which catalog plugins work on Linux (with zsh):

| Plugin | On Linux |
|---|---|
| Websites (`website-uptime`) | works (curl); the certificate-expiry check uses BSD `date -j` and is skipped |
| GitHub Actions (`github-actions`) | works with `gh` installed and logged in |
| Disk space (`disk-space`) | partly: sees only `/` (it lists `/Volumes/*`); *Show disks* and the Storage settings link are macOS-only |
| Capture One backups, Lightroom backups | macOS only (BSD `stat -f`, macOS apps) |
| Time Machine (`tmutil`), Homebrew | macOS only |

Your own plugins can use any interpreter (`#!/bin/sh`, `#!/usr/bin/env python3`, …).

### Apps, Folders, Shelf

- **App launcher**: the pinned apps (desktop entry ids in `settings.json → pinnedApps`). The first
  run pins one installed app per group, like the Mac's defaults: file manager, browser(s), editor,
  terminal, system monitor, system settings. A dot under a tile = that app has a window
  (Wayland toplevels matched to desktop entries). Click to launch (the panel closes); right-click
  for Open / Quit (closes its windows) / Remove. **Hold <kbd>Alt</kbd>** or click **Edit** to
  reorder by dragging and remove with −; the dashed **Add** tile and the ⚙ menu → *Add apps…*
  open a searchable picker of every installed app. The ⚙ menu also has 4 / 5 / 6 columns, Show
  names and Reset to defaults. Running apps that are not pinned show below; click one to pin it.
  Drop a `.desktop` file on the grid to pin it.
- **Quick folders**: pinned folders (`settings.json → folders`; the first run pins Desktop,
  Downloads and Documents from `xdg-user-dir`, plus `~/Dev`, `~/Developer` or `~/Projects` if they
  exist) and the dev servers' project folders. Click = file manager (`xdg-open`), <kbd>Ctrl</kbd>
  click = terminal in that folder, <kbd>Alt</kbd> click = editor, <kbd>Shift</kbd> click = copy
  the path. Pin a folder by dropping it on the grid, or with **Add** (type or paste a path; `~`
  works). The terminal and editor are detected (`$TERMINAL`, then kitty, ghostty, foot, …;
  Cursor, VS Code, Zed, …) or set in `settings.json` (`terminal`, `editor`).
- **Shelf**: drop files on the rail (or on the open Shelf) and they stay there as references,
  saved in `~/.local/share/Railside/shelf.json`. Drag a row out to any app (it is offered as
  `text/uri-list` and `text/plain`); hover a row for Open, Show in Files, Copy path, Remove.
  Missing files show in orange.

**Drag and drop on Wayland — what works and what doesn't** (tested on Hyprland 0.57 with
Quickshell 0.3):

- Dropping files from another Wayland app onto the visible rail works: the panel opens on the
  Shelf and the files are added.
- Dragging a shelf row out to another Wayland app works; the target receives `text/uri-list`
  and `text/plain`.
- With **auto-hide on**, the hidden rail can't be revealed by a drag: pointer hover is not
  delivered during a Wayland drag, so the reveal zone never fires. Reveal the rail first (move the
  pointer to the edge), or keep auto-hide off if you use the shelf a lot.
- The open panel closes when you click outside it (Hyprland focus grab), so start the drag in the
  other app **before** opening the panel, or drop onto the rail itself.
- There is no folder picker in the panel (layer-shell surfaces can't host a portal dialog), so
  folders are added by drop or by typing a path.
- Xwayland apps can drag into Wayland apps on Hyprland, but that wasn't tested here.

### Clipboard, Notes, Tools

- **Clipboard history** is kept in memory only and never written to disk. One `wl-paste --watch`
  (wl-clipboard ≥ 2.x, a compositor with the data-control protocol) reports each new selection.
  Skipped: anything a password manager marks as sensitive (`x-kde-passwordManagerHint`, which
  wl-clipboard reports as `CLIPBOARD_STATE=sensitive`), images and other non-text data, and what
  was already on the clipboard when Railside started. Files copied in a file manager
  (`text/uri-list`) show by name and are copied back as a uri-list. Click a row to copy it back
  (`wl-copy`); right-click for Copy / Pin / Remove; search, pause, clear (keeps pinned). The source
  app icon is the window that was focused when the copy happened. Recording runs only while the
  Clipboard section is on the rail (hide it in Settings → Sections to stop it). Up to 60 items.
- **Quick notes** are saved to `~/.local/share/Railside/notes.json` in the Mac's format
  (`[{id, text, updated}]`, dates as seconds since 2001), 600 ms after you stop typing.
  Right-click a note: Copy / Delete.
- **Quick tools** run `railside tools …` (the Mac's RailsideCore code): calculator (`15% × 80`,
  `sqrt(2)`, `12 × (3 + 4)`; Italian decimal comma when the panel is in Italian), lorem ipsum,
  16 text transforms, UUIDs, timestamps.

All system data comes from one long-running `railside watch --interval 2 --top 40` (one JSON
object per line). If it exits it is restarted after 2 s; if the CLI is missing the rail shows "–"
and the panel explains how to install it (retried every 10 s). The watch is started with
`RAILSIDE_LANGUAGE` (the panel's language) and `RAILSIDE_LOCALIZATIONS` (the repo's `Resources/`),
so headlines and labels come back in Italian when the panel is in Italian; changing the language
restarts it.

## Settings

Open the Settings window with the gear in the panel footer (as on the Mac), a right-click on
the rail, or `qs ipc … call railside settings [general|rail|sections|plugins|about]`. Settings are
saved to `~/.config/railside/settings.json` (data such as notes goes to
`~/.local/share/Railside/`). Pages:

- **General**: language (English / Italiano / system, from `LC_ALL`/`LC_MESSAGES`/`LANG`), launch
  at login, other listening ports in Dev, the key-bind line to copy.
- **Side rail**: screen edge (right/left), display, holiday lights (Dec 1 – Jan 7), values under
  the rings, auto-hide with show/hide delays, reveal area and handle. While the Settings window is
  open the rail never hides, so you can see your changes.
- **Sections**: drag rows to reorder, the eye hides a section, the link joins it to the one above
  (same rules as the Mac's `ModuleSlots`: a link to a hidden section starts a new ring). A live
  mini rail previews the result; a warning shows when the screen fits fewer rings than slots (the
  last slots then share the last ring). *Reset to defaults* restores the Mac layout.
- **Plugins**: see *Plugins* above. **About**: version (`git describe`),
  privacy note, file locations.

**Launch at login.** If a systemd user session is running (`graphical-session.target` active), the
switch installs and enables `~/.config/systemd/user/railside.service`. Otherwise (Hyprland
started without systemd, as on this machine) Railside never edits your Hyprland config: the page
shows the line to copy, and says when your config already starts it.

Italian strings come from `Resources/it.lproj/Localizable.strings` (the Mac's own table), plus
`linux-it.json` for the few Linux-only strings.

## Install

The latest release, prebuilt for x86_64 and aarch64 (per user, no `sudo`):

```sh
curl -fsSL https://raw.githubusercontent.com/anhonestboy/railside/main/linux/get.sh | sh                 # install or update
curl -fsSL https://raw.githubusercontent.com/anhonestboy/railside/main/linux/get.sh | sh -s -- --uninstall # remove (settings are kept)
```

It downloads `railside-linux-<arch>.tar.gz` from the release, checks its sha256 and runs the
`linux/install.sh` inside it. The prebuilt CLI needs glibc 2.35 or later and libcurl (Fedora 36+,
Ubuntu 22.04+, Debian 12+, Arch). `RAILSIDE_VERSION=0.4.0` installs a given release.

From a checkout instead (to run your own changes):

```sh
linux/install.sh               # builds the CLI and installs everything
linux/install.sh --uninstall   # removes it again (settings are kept)
```

It builds `railside` with Swift 6 if it's installed, otherwise in a `swift:6.1` container with
podman or docker (the first run downloads about 3 GB). Either way it installs:

| Path | What |
|---|---|
| `~/.local/bin/railside` | the CLI (the panel runs `railside watch`) |
| `~/.local/share/railside/linux/quickshell` | the panel |
| `~/.local/share/railside/Resources` | translations and icon |
| `~/.local/share/fonts/MaterialSymbolsRounded.ttf` | icon font, only if it's missing |

Settings, notes and plugin permissions live in `~/.config/railside` and
`~/.local/share/Railside`; the installer never touches them. Run it again to update; it restarts
a running panel. `--binary PATH` installs an already built `railside-cli` instead of building.
`linux/package.sh X.Y.Z` builds the release archive (the release workflow runs it).

## Requirements

- Quickshell 0.3.x with Qt 6.9 or later (Fedora: `sudo dnf install quickshell`), on a
  wlroots/Hyprland compositor: it uses layer-shell and `HyprlandFocusGrab`; on other compositors
  click-outside-to-close won't work, everything else should.
- `wl-clipboard` for the Clipboard section, `zsh` for plugins.
- The `railside` CLI, found as `$RAILSIDE_BIN`, then on `PATH`, then `~/.local/bin/railside`
  (the installer puts it there).
- Fonts (optional): *Inter* for text and *Material Symbols Rounded* for the icons. Without them
  Qt's default font and plain glyphs are used.

Tested on Fedora Asahi Remix (MacBook Pro M1 Pro) with Hyprland 0.57 and Quickshell 0.3.2. The
CLI is also built and tested on x86_64 in CI. Other machines and desktops are untested: reports
welcome.

## Run / stop

```sh
qs -p ~/.local/share/railside/linux/quickshell                 # foreground, logs to the terminal
setsid -f qs -p ~/.local/share/railside/linux/quickshell > /tmp/railside-qs.log 2>&1   # detached
qs -p ~/.local/share/railside/linux/quickshell -d -n          # or: daemonize, no duplicate
qs kill -p ~/.local/share/railside/linux/quickshell           # stop it (other qs configs keep running)
qs log -p ~/.local/share/railside/linux/quickshell            # read its log
```

From a checkout you can also run `qs -p linux/quickshell` directly while developing (Quickshell
reloads the QML on save).

It runs as its own Quickshell config and does not touch `~/.config/quickshell`. Environment
variables:

| Variable | Effect |
|---|---|
| `RAILSIDE_BIN=/path/to/railside` | use this CLI |
| `RAILSIDE_SCREEN=eDP-1` | put the rail on this output when Settings → Display is "First screen" |
| `RAILSIDE_DEBUG=1` | log ring/bar creation (to check that data refreshes reuse them) |

To start it at login, add to your Hyprland config (Lua, Hyprland ≥ 0.55):

```lua
hl.on("hyprland.start", function()
    hl.exec_cmd("qs -p ~/.local/share/railside/linux/quickshell -d -n")
end)
```

(legacy `hyprland.conf`: `exec-once = qs -p ~/.local/share/railside/linux/quickshell -d -n`)

## IPC

Target `railside`. Add `-p ~/.local/share/railside/linux/quickshell` so `qs` finds the instance:

```sh
Q="qs ipc -p $HOME/.local/share/railside/linux/quickshell call railside"
$Q toggle                    # show / hide the whole rail
$Q show
$Q hide
$Q open health               # open a module: health | dev | processes | sensors → true / false
$Q open cpu                  # aliases: cpu ram memory apps → processes; ports servers → dev;
                             #          temps thermal battery power → sensors
$Q toggleModule dev          # open it, or close it if it is already open
$Q close
$Q settings sections         # open Settings on a page: general | rail | sections | plugins | about
$Q open settings             # same, on General
$Q status                    # "live · dev", "missing · railside CLI not found…", …
$Q focus                     # the panel's focused item while it holds the keyboard, else "" (tests)
qs ipc -p ~/.local/share/railside/linux/quickshell show   # list the functions
```

### Suggested key binds

Not installed automatically. For a Lua config (`~/.config/hypr/hyprland.lua`, Hyprland 0.55+):

```lua
local rs = "qs ipc -p ~/.local/share/railside/linux/quickshell call railside "
hl.bind("SUPER + ALT + N", hl.dsp.exec_cmd(rs .. "toggleModule health"), { description = "Railside: open/close" })
hl.bind("SUPER + ALT + D", hl.dsp.exec_cmd(rs .. "toggleModule dev"),    { description = "Railside: dev servers" })
hl.bind("SUPER + ALT + P", hl.dsp.exec_cmd(rs .. "toggleModule processes"), { description = "Railside: processes" })
hl.bind("SUPER + ALT + S", hl.dsp.exec_cmd(rs .. "toggleModule sensors"), { description = "Railside: sensors" })
hl.bind("SUPER + ALT + B", hl.dsp.exec_cmd(rs .. "toggle"),             { description = "Railside: show/hide rail" })
```

Legacy `hyprland.conf`:

```ini
$rs = qs ipc -p ~/.local/share/railside/linux/quickshell call railside
bind = SUPER ALT, N, exec, $rs toggleModule health
bind = SUPER ALT, D, exec, $rs toggleModule dev
bind = SUPER ALT, P, exec, $rs toggleModule processes
bind = SUPER ALT, S, exec, $rs toggleModule sensors
bind = SUPER ALT, B, exec, $rs toggle
```

<kbd>Super</kbd><kbd>Alt</kbd><kbd>N</kbd> mirrors the macOS app's <kbd>⌥</kbd><kbd>⌘</kbd><kbd>N</kbd>.

## Files

```
shell.qml          ShellRoot: the rail window, the Settings window, IpcHandler "railside"
Store.qml          singleton: the `railside watch` Process, parsed frame, histories, actions
Settings.qml       singleton: ~/.config/railside/settings.json (debounced save)
Modules.qml        singleton: module registry, Sections layout → slots (groups), ring gauges
Ui.qml             singleton: open module / group / Settings, rail visibility, aliases
NotesStore.qml     singleton: notes.json (debounced save)
AppsStore.qml      singleton: pinned apps, desktop entries, running apps (toplevels), launch/quit
FoldersStore.qml   singleton: pinned folders, xdg-user-dir seeding and icons
ShelfStore.qml     singleton: shelf.json, file info (size, MIME icon), uri helpers
ClipboardStore.qml singleton: in-memory clipboard history from `wl-paste --watch`
PluginStore.qml    singleton: `railside plugins --json`, permissions, schedules, actions, notifications
PluginCatalogStore.qml singleton: catalog, install/remove, View code, Add from folder, settings.json
Menus.qml          singleton: opens the panel's right-click ContextMenu
I18n.qml           singleton: en / it / system; reads Resources/it.lproj + linux-it.json
Theme.qml          singleton: Mac metrics, colors, motion, number/byte/time formatting
Autostart.qml      singleton: systemd user unit or the Hyprland line to copy
SystemActions.qml  singleton: xdg-open, file manager, editor, terminal, wl-copy
RailWindow.qml     layer-shell PanelWindow: RailShape body, morph, auto-hide, focus grab, tooltip
Rail.qml           one RailItem per slot
Panel.qml          header, tabs, module, footer (stats, esc, Settings gear)
components/        RailShape, Ring, RailItem, Tooltip, Card, Tile, Bar, MemoryBar, Keyed, Segmented, Switch,
                   ContextMenu, CopyButton, CliJson (runs `railside …` and parses its JSON), DashedRect,
                   AccentPill, …
modules/           Health, Dev (+ ServerRow), Processes, Sensors, Apps, Folders, Shelf, Clipboard, Notes,
                   Tools, Plugin, IssueRow, NoDataView
settings/          SettingsWindow, SettingsCard, SettingsRow, SectionsPage, PluginsPage
```

## Known gaps

- One rail, on one output.
- Catalog plugins need zsh (see *Plugins*); some are macOS-only.
- Plugin logs may start with glibc's "no version information available" warning about `libcurl`
  (the CLI links the host's libcurl); it is harmless.
- Drag and drop: see the Wayland notes under *Apps, Folders, Shelf*.
- Quit (Apps) closes the app's windows through the toplevel protocol; an app that keeps running
  without windows (tray apps) is not stopped.
- Apps are matched to windows by `app_id` → desktop entry (Quickshell's heuristic); a few apps
  with an unusual `app_id` won't get their running dot.
- The clipboard only records text and files (no images), and only while Railside runs.
- Copying from the panel (Copy buttons, clipboard rows) uses `wl-copy`, which stays in the
  background to serve the data until something else is copied — normal for Wayland.
- Numbers inside CLI-made sentences (e.g. "swap a 1.1 GB") keep a decimal point in Italian; the
  panel's own numbers use a decimal comma.
- Stop uses `railside kill <first port>` (the whole process tree); a server without a port gets
  `kill -TERM <rootPID>`, which does not reach its children.
- "Idle" is computed by the long-running `railside watch`, so a server only becomes idle after
  15 minutes of watching it; restarting the panel resets the clock.
- The open panel takes the keyboard (for <kbd>Esc</kbd>) through a Hyprland focus grab while it is
  open; a key bind that opens it therefore moves keyboard focus until it closes.
- Asahi has no CPU temperature sensor: the Sensors ring shows the hottest sensor available
  (Wi-Fi module, charge regulator, SSD…) and the Health tile shows the SSD temperature.
