<p align="center">
  <img src="Resources/AppIcon-1024.png" width="128" alt="Railside icon">
</p>

<h1 align="center">Railside</h1>

<p align="center">
  A notch on the side of your Mac's screen that shows what's eating your resources —<br>
  built for developers who end up with five forgotten <code>next dev</code> servers and 9 GB of swap.
</p>

<p align="center">
  <a href="https://github.com/anhonestboy/railside/actions/workflows/ci.yml"><img src="https://github.com/anhonestboy/railside/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-black" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Linux-beta-yellow" alt="Linux beta">
  <img src="https://img.shields.io/badge/Swift-6-orange" alt="Swift 6">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT"></a>
</p>

<p align="center">
  <img src="docs/screenshots/demo.gif" width="480" alt="Railside: hover a ring, open the panel, stop an idle dev server">
</p>

## What it does

A slim black rail lives on the edge of your screen. Each ring is a live metric; click one and
the notch grows into a panel, like the Dynamic Island. Hover a ring for details.

<p align="center">
  <img src="docs/screenshots/health.png" width="420" alt="Railside: system health panel">
  <img src="docs/screenshots/dev.png" width="420" alt="Railside: dev servers and ports">
</p>

| | |
|---|---|
| **Dev servers** | Every running dev server — Next.js, Vite, Nuxt, Astro, Remix, Storybook, Expo, Angular, Webpack, plain Node/Bun/Deno — grouped per project: ports, RAM and CPU of the *whole* process tree (npm + workers + esbuild…), git branch, idle time. Open `localhost`, Finder, your editor or a terminal, or stop it. "Stop idle" frees RAM in one click. |
| **Health** | A 0–100 score from memory pressure, swap, temperature, thermal throttling, disk space and battery wear, with suggestions that jump to the right place. |
| **Processes** | Apps grouped by bundle (Chrome + its 40 helpers = one row), sorted by memory or CPU. CPU and RAM share one ring on the rail. |
| **Sensors** | CPU/SSD/battery temperatures (Apple Silicon HID, SMC on Intel), fan speeds, total power draw, thermal state. |
| **Apps** | A launcher grid: pin as many apps as you like, running indicator, 4/5/6 columns. Hold <kbd>⌥</kbd> (or click Edit) to reorder and remove. |
| **Folders** | Pinned folders plus the projects of running dev servers. <kbd>⌘</kbd>-click opens a terminal, <kbd>⌥</kbd>-click your editor. |
| **Shelf** | "Drop it here": drag files onto the rail to keep temporary references, then drag them out to any app, upload dialog or Finder window. Nothing is moved. |
| **Clipboard** | Searchable history of copied text and files, with pinning. Memory only, never written to disk; items from password managers are ignored. |
| **Notes** | Quick notes, saved locally. |
| **Tools** | Raycast-style: calculator (`15% × 80`, `sqrt(2)`, `2^10`), lorem ipsum, case/Base64/URL/JSON/hash transforms, UUIDs, Unix ↔ ISO timestamps. |
| **Plugins** | Your own scripts as sections: a backup, a sync or a monitor writes a `status.json` and gets a ring, a panel with issues and how to fix them, buttons like "Run now", and a notification when it fails or stops running. No code is loaded. Install them in one click from Settings → Plugins: Time Machine, disk space, Capture One and Lightroom backups, website uptime, GitHub Actions, Homebrew — or [write your own](examples/plugins). |

<p align="center">
  <img src="docs/screenshots/rail.png" width="300" alt="Rail with a tooltip">
  <img src="docs/screenshots/shelf.png" width="300" alt="Shelf">
  <img src="docs/screenshots/tools.png" width="300" alt="Quick tools">
</p>

Everything is configurable in **Settings**: language (English, Italian, or the system's),
launch at login, screen edge and display, auto-hide with show/hide delays, and **Sections** —
drag to reorder, hide what you don't use, link sections so they share a ring and become tabs.

<p align="center">
  <img src="docs/screenshots/settings.png" width="640" alt="Settings: sections">
</p>

There's also a CLI:

```console
$ railside ls
PROJECT          FRAMEWORK    PORTS   RAM      CPU   PID    COMMAND
storefront       Next.js dev  :3000   1.8 GB   4%    36540  npm run dev
admin-dashboard  Vite dev     :5173   410 MB   0%    36542  npm run dev

$ railside kill 3000     # stops the whole process tree
$ railside ports | top | health | sensors | plugins | ls --json
$ railside status backup --state ok --summary "312 new photos"   # feed a status plugin
$ railside plugins catalog | install disk-space | remove disk-space
```

## Install

Railside is distributed through Homebrew (it can't live on the App Store, see [How it works](#how-it-works)).

```sh
brew trust anhonestboy/tap            # Homebrew 7+: trust the tap once
brew install anhonestboy/tap/railside # prebuilt on Apple Silicon (macOS 15+); Intel builds from source
brew services start railside          # start now and at every login
```

Or download **`Railside-x.y.z.dmg`** from [Releases](https://github.com/anhonestboy/railside/releases)
and drag Railside to Applications. Releases aren't notarized yet (no paid Apple Developer ID), so
macOS blocks the first launch: open **System Settings → Privacy & Security** and click
**Open Anyway** — or run `xattr -dr com.apple.quarantine /Applications/Railside.app` once.
Homebrew installs don't need this step.

**Updates:** Settings → Updates checks for new versions on both channels. The DMG build updates
itself (Sparkle, signed with EdDSA); the Homebrew build runs `brew upgrade` for you.

**Shortcut:** <kbd>⌥</kbd><kbd>⌘</kbd><kbd>N</kbd> opens and closes the panel from any app.
**Settings:** menu bar icon → Settings…, or the gear in the panel.

### Linux (beta)

The same rail on Linux, rebuilt with [Quickshell](https://quickshell.org) for Wayland
compositors (developed on Hyprland, on Fedora Asahi Remix). The `railside` CLI and the plugins
are the same as on the Mac.

```sh
curl -fsSL https://raw.githubusercontent.com/anhonestboy/railside/main/linux/get.sh | sh
```

It installs the prebuilt release for x86_64 or aarch64 in your home folder (no `sudo`); run it
again to update. It needs [Quickshell](https://quickshell.org) 0.3 (Fedora: `sudo dnf install
quickshell`). Requirements, start at login, keyboard shortcuts, building from source and what
differs from the Mac: [linux/quickshell/README.md](linux/quickshell/README.md). It's a beta,
tested on Fedora Asahi Remix with Hyprland so far: reports from other setups are welcome.

## Privacy

Railside has no telemetry and collects nothing. It goes online only to check for updates on
GitHub (once a day, can be turned off in Settings → Updates) and to load the plugin catalog while
Settings → Plugins is open. Everything it shows is read locally from your Mac. Clipboard history lives in memory only and skips anything password
managers mark as concealed. Notes are stored in `~/Library/Application Support/Railside/`.

## How it works

- **Processes** are read with `libproc` (`proc_pid_rusage` for the same "Memory" Activity
  Monitor shows), argv with `KERN_PROCARGS2`, the working directory with `PROC_PIDVNODEPATHINFO`.
- **Ports** come from each process' socket file descriptors (`proc_pidfdinfo`) — no `lsof`.
- **Dev servers**: JS runtimes inside a folder with `package.json` that look like a framework
  or listen on a port climb to their root (`npm run dev`, `pnpm`, `turbo`… through `sh -c`),
  and the root owns its whole subtree. An editor's terminal host is never included.
- **Temperatures** use the private IOKit HID event API on Apple Silicon; **fans and power**
  the AppleSMC user client.
- A full sample of ~700 processes takes ~60 ms; it runs every 1.5 s with the panel open and
  every 4 s otherwise.

Reading other processes and private IOKit APIs isn't allowed in the App Sandbox, hence no App
Store. Railside never needs root: what it can't read (other users' processes) is skipped, and
it only ever stops processes you own.

**Known limitations:** other users' processes (`WindowServer`, `kernel_task`) aren't visible
without root; some Macs expose no GPU temperature; building from source needs full Xcode
(the macOS 27 Command Line Tools lack the SwiftUI macro plugin).

## Build from source

Requires macOS 14+ and Xcode 16+.

```sh
git clone https://github.com/anhonestboy/railside && cd railside
swift build && swift test
swift run railside-cli ls                # the data layer, in the terminal
RAILSIDE_OPEN=dev swift run Railside     # the app, with the Dev section open
scripts/build-app.sh                     # → dist/Railside.app (+ zip)
```

Dev conveniences (environment variables, read at launch):

| Variable | Effect |
|---|---|
| `RAILSIDE_OPEN=<module>` | open a section (`health`, `dev`, `processes`, `sensors`, `apps`, `folders`, `shelf`, `clipboard`, `notes`, `tools`) |
| `RAILSIDE_SETTINGS=<page>` | open Settings (`general`, `rail`, `sections`, `plugins`, `updates`, `about`; `plugins/<id>` opens a plugin's settings) |
| `RAILSIDE_DEMO=1` | open → switch tab → close → reopen, to check animations |
| `RAILSIDE_HOVER=gauge-cpu-ram` | fake hover, to check a tooltip |
| `RAILSIDE_OPTION=1` | fake <kbd>⌥</kbd>, to check the launcher's edit mode |
| `RAILSIDE_PLUGINS_DIR=<path>` | read status plugins from another folder (also honored by `railside status`) |
| `RAILSIDE_QUIET=1` | no plugin notifications (demos, screenshots) |

`swift scripts/screenshots.swift docs/screenshots` regenerates the README images: it captures
only Railside's windows and composites them on a neutral background, with preferences passed as
launch arguments (your own settings are untouched).

## Architecture

```
Sources/
  CRailsidePrivate/    C shims: private IOKit HID (temperatures), AppleSMC (fans, power)
  RailsideCore/        data layer, no UI — used by the app, the CLI and the tests
    Processes/         libproc: process table, argv, cwd, listening ports, kill
    Dev/               framework detection, project/git resolution, process-tree grouping
    System/            CPU, memory, swap, pressure, sensors, SMC, battery, disk
    Health/            explainable health score + suggestions
    Tools/             calculator, lorem ipsum, text transforms, timestamps
    Plugins/           status plugins: manifest/status model, loading, action safety
    Util/              formatting, localization
    SystemSampler      one actor, one pass over the system → SystemSnapshot
  RailsideUI/          SwiftUI
    Module/            NotchModule protocol + registry
    Store/             MonitorStore (sampling), NotchState (expansion), ModuleLayout (sections), settings
    Shell/             the morphing notch, rail, panel, group tabs
    Components/        theme, motion tokens, tooltips, shared controls
    Modules/           Health, Dev, Processes, Sensors, Apps, Folders, Shelf, Clipboard, Notes, Tools,
                       and the generic Plugins section
    Settings/          the Settings window
  Railside/            AppKit host: non-activating NSPanel on the screen edge, hotkey, menu, tooltips
  RailsideCLI/         the `railside` command
```

### Writing a section

```swift
struct DockerModule: NotchModule {
    let id = "docker"
    var title: String { L("Docker") }
    let symbol = "shippingbox"

    func gauges(_ context: ModuleContext) -> [RailGauge] { … }   // the ring (can carry an inner ring)
    func content(_ context: ModuleContext) -> AnyView { … }      // the panel
}
```

A section that only reports on an external job doesn't need Swift at all: write a
[status plugin](docs/plugins.md). For everything else, register it in `ModuleRegistry.builtIn` and give it a default slot in `ModuleLayout.defaultItems`
(users can then move, hide or join it in Settings). Read data from `context.store.snapshot`; add
new readers to `SystemSampler` so everything is sampled once per tick. Put details in the gauge's
`tooltip:` — the rail has no text captions.

**Motion:** all animations are scoped (`.animation(_:value:)`) and defined in `Motion`; the AppKit
window is only resized *between* animations, so data refreshes never make anything slide.

**Localization:** keys are the English strings. Wrap user-visible text in `L("…")`, add the
translation to `Resources/it.lproj/Localizable.strings`, and run `python3 scripts/check-l10n.py it`.
A new language is a new `.lproj` folder.

## Releasing

Add a `## [X.Y.Z]` section to `CHANGELOG.md`, commit, then:

```sh
scripts/release.sh X.Y.Z
```

It tags the version, waits for the release workflow (universal zip + DMG + Sparkle appcast signed
with the `SPARKLE_ED_PRIVATE_KEY` secret), opens the formula bump in `anhonestboy/homebrew-tap`,
waits for the bottles and publishes them. With Developer ID secrets the release is also signed and
notarized. ([Formula template](packaging/homebrew/railside-formula.rb).)

Homebrew disables unsigned *casks* but not *formulae*, so the formula + bottles route needs no paid
Apple Developer account. A notarized cask ([template](packaging/homebrew/railside.rb)) can come later.

## Roadmap

- AI subscription usage (Claude / ChatGPT limits) — opt-in, as only undocumented endpoints exist
- Docker containers section
- Images in clipboard history
- More languages

## Contributing

Issues and pull requests are welcome — see [CONTRIBUTING.md](CONTRIBUTING.md). Security issues:
[SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE)
