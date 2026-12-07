# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.1.1] — 2026-12-07

### Added
- Drag-to-install disk image (`Railside-x.y.z.dmg`) in every release.
- Homebrew bottles for macOS 15+ (Apple Silicon and Intel): no Xcode needed to install.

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

[Unreleased]: https://github.com/anhonestboy/railside/compare/v0.1.1...HEAD
[0.1.1]: https://github.com/anhonestboy/railside/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/anhonestboy/railside/releases/tag/v0.1.0
