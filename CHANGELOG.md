# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.4.2] — 2026-12-11

### Fixed
- macOS: Railside quit as soon as a plugin sent its first notification (a plugin in error, stale
  or stuck), often right after login. The notification callback ran off the main thread and the
  Swift 6 runtime check stopped the app. Affected 0.3.0–0.4.1.
- macOS: the same kind of crash could hit the old instance when restarting after a Homebrew update.

## [0.4.1] — 2026-12-09

### Fixed
- Settings → Plugins: with longer labels (Italian) the buttons of an installed plugin wrapped one
  letter per line. They keep their width now, Remove is a trash icon (it still asks first) and the
  name and description truncate.

### Changed
- Settings → Plugins: an installed plugin with a newer version in the catalog shows **Update** on
  its own row, next to **Settings**, instead of only further down in the catalog.

## [0.4.0] — 2026-12-08

### Added
- **Linux (beta).** The rail on Wayland, rebuilt with Quickshell (developed on Hyprland, Fedora
  Asahi Remix): every section, settings, plugins, clipboard, shelf, notes and tools. Install or
  update with `curl -fsSL https://raw.githubusercontent.com/anhonestboy/railside/main/linux/get.sh | sh`
  (prebuilt for x86_64 and aarch64, per user, no sudo). See `linux/quickshell/README.md`.
- `railside watch`: one JSON line per sample, for panels and status bars.
- Plugin catalog entries declare their platforms; macOS-only plugins are hidden on Linux.

### Changed
- Plugin permissions also cover hidden files in the plugin's folder and, for `open` actions on the
  plugin's own files, the plugin's code: editing them asks again. Settings can't use names that
  change how the shell or an interpreter runs (`ZDOTDIR`, `BASH_ENV`, `NODE_OPTIONS`, `LD_*`…).
- `railside tools uuid` prints lowercase UUIDs by default, like the Tools section (`--uppercase`).

### Fixed
- `railside tools timestamp`, `tools lorem` and `watch --interval` no longer crash on huge or
  infinite numbers.

## [0.3.2] — 2026-12-08

### Added
- Settings → Side rail → **Values under the rings**: turn the numbers off for smaller rings and a
  shorter rail (the values stay in the tooltips).

### Fixed
- The highlight behind a ring (hover, open section) had no margin around the ring and its value.
- Installing from the catalog could fail with a checksum error for a few minutes after the catalog
  changed (GitHub's CDN served an older index). The catalog and its files are now read from the
  latest commit, so they always match.
- Settings → Plugins: long plugin names no longer wrap next to the buttons.
- With many rings the rail was taller than the open panel, and the top and bottom rings stuck out
  of its outline: the panel now grows to the rail's height.
- The rail never gets taller than the screen: rings that don't fit share the last one, as tabs
  (Settings → Sections says so).

## [0.3.1] — 2026-12-08

### Added
- Plugin settings: a plugin declares its options in `manifest.json` (text, number, toggle, list,
  folder, folders) and Railside shows a form — Settings → Plugins → **Settings**, or the button in
  the plugin's panel. **Save and check now** runs it again. No more editing scripts to add a website.
  Scripts read them with `eval "$(railside settings <id>)"`; settings never revoke a permission and
  survive updates.
- Settings → Side rail → **Reveal area**: how much of the screen edge brings the hidden rail back
  (small, medium, large, whole edge), and **Show handle** to hide the bar left on the edge.

### Changed
- The examples' options moved from the top of `run.sh` to their settings form.

## [0.3.0] — 2026-12-08

### Added
- **Settings → Plugins**: installed plugins (show, open their folder, move to the Trash), the
  plugin catalog with screenshots, descriptions and the code to read before installing, one-click
  **Install** and **Update**, and **Add from folder…** for plugins shared outside the catalog.
- The plugin catalog: `examples/plugins/index.json`, built by `scripts/plugin-index.py` with the
  SHA-256 of every file and checked in CI. Installs are verified against it; on an update your
  edited files are kept as `<name>.previous` and the last status is kept.
- `railside plugins catalog | install <id> | remove <id>`.
- Plugin manifests can have a `description` and an `author`.

### Changed
- A plugin command's permission is also tied to a hash of the plugin's code: editing or updating
  `run.sh` asks again before running it.

### Fixed
- A section joined to a hidden or missing one (e.g. a plugin whose folder is gone) no longer
  becomes a tab of an unrelated ring: it gets its own.

## [0.2.1] — 2026-12-07

### Added
- Plugins can declare a `schedule`: Railside runs the command every N minutes, after you allow it
  once in the panel. macOS then asks once for access to external disks or Photos, instead of
  silently blocking a background LaunchAgent ("Operation not permitted").
- `{dir}` in plugin commands and paths expands to the plugin's folder.
- `capture-one-backups` example: checks Capture One's own catalog backups and a clone/sync copy
  of each catalog (Carbon Copy Cloner, ChronoSync, rsync…).

### Changed
- The examples' installer no longer creates LaunchAgents (and removes the ones it created before):
  the examples use `schedule`.

## [0.2.0] — 2026-12-07

### Added
- Status plugins: an external script writes `status.json` in
  `~/Library/Application Support/Railside/Plugins/<id>/` and gets a section — ring, panel with
  issues and fixes, actions — without recompiling Railside. Data only, no code is loaded.
  See [docs/plugins.md](docs/plugins.md).
- Plugins turn orange when their job hasn't run for `stale_after_hours`, and send one notification
  when they fail or go stale.
- Plugin commands run detached, without a shell, after a one-time permission tied to the exact
  command (Settings → Sections → Plugins to revoke). Opening apps or scripts needs permission too.
- `railside status <plugin> --state …` writes a plugin's status atomically; `railside plugins`
  lists them.
- Ready-made plugins in [examples/plugins](examples/plugins) — Time Machine, disk space, Lightroom
  catalog backups, website uptime (with HTTPS certificate expiry), GitHub Actions, Homebrew — with a
  one-line installer that schedules them with launchd, and a 5-minute tutorial.

### Fixed
- Settings: "Aggiornamenti" wrapped onto two lines in the sidebar when an update was available.

## [0.1.3] — 2026-12-07

### Changed
- Holiday lights now run from December 1 to January 7.

## [0.1.2] — 2026-12-07

### Added
- Settings → Updates on both channels: automatic daily check (can be turned off), "Check now",
  what's new, and a one-click update.
- In-app updates for the DMG/zip build with Sparkle 2 (EdDSA-signed, no Apple Developer ID needed).
- Homebrew builds check the tap's formula and update with `brew upgrade` in the background,
  then relaunch. They don't ship the Sparkle updater.
- A dot on the panel's gear and an "Update to x.y.z…" menu item when a new version is out.
- `scripts/release.sh X.Y.Z`: tag, release, tap bump and bottles in one command.
- 🎄 Holiday lights: old-fashioned colored bulbs around the notch from December 20 to January 7
  (Settings → Side rail to turn them off; static with Reduce Motion).

## [0.1.1] — 2026-12-07

### Added
- Drag-to-install disk image (`Railside-x.y.z.dmg`) in every release.
- Homebrew bottles for macOS 15+ on Apple Silicon: no Xcode needed to install (Intel Macs build
  from source; the DMG is universal).

### Fixed
- Tooltips with wrapping text were clipped at the top and bottom.
- Singular forms ("1 copied item", "1 note"…) in English and Italian.

## [0.1.0] — 2026-12-07

First public release.

### Added
- Side rail glued to the screen edge that morphs into a panel (Dynamic Island–style motion),
  global shortcut ⌥⌘N, custom tooltips, auto-hide with configurable show/hide delays, left or
  right edge, display choice.
- Sections: Health (0–100 score + suggestions), Dev servers (per-project process trees, ports,
  git branch, idle detection, stop idle), Processes (grouped by app), Sensors (temperatures,
  fans, power), Apps launcher, Folders, Shelf, Clipboard history, Quick notes, Quick tools
  (calculator, lorem ipsum, text transforms, UUID, timestamps).
- Settings window: language, launch at login, rail options, Sections (reorder, hide, share rings).
- `railside` CLI: `ls`, `ports`, `top`, `health`, `sensors`, `kill <port>`, `--json`.
- English and Italian localizations.
- Homebrew formula and cask templates, CI and release workflows.

[Unreleased]: https://github.com/anhonestboy/railside/compare/v0.4.1...HEAD
[0.4.1]: https://github.com/anhonestboy/railside/compare/v0.4.0...v0.4.1
[0.4.0]: https://github.com/anhonestboy/railside/compare/v0.3.2...v0.4.0
[0.3.2]: https://github.com/anhonestboy/railside/compare/v0.3.1...v0.3.2
[0.3.1]: https://github.com/anhonestboy/railside/compare/v0.3.0...v0.3.1
[0.3.0]: https://github.com/anhonestboy/railside/compare/v0.2.1...v0.3.0
[0.2.1]: https://github.com/anhonestboy/railside/compare/v0.2.0...v0.2.1
[0.2.0]: https://github.com/anhonestboy/railside/compare/v0.1.3...v0.2.0
[0.1.3]: https://github.com/anhonestboy/railside/compare/v0.1.2...v0.1.3
[0.1.2]: https://github.com/anhonestboy/railside/compare/v0.1.1...v0.1.2
[0.1.1]: https://github.com/anhonestboy/railside/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/anhonestboy/railside/releases/tag/v0.1.0
