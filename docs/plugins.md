# Status plugins

A status plugin adds a section to Railside **without recompiling it**. An external script — a
backup, a sync, a monitor — writes a small JSON file at the end of each run, and Railside shows it:
a ring on the rail, a panel with what happened, what went wrong and how to fix it, and a few
buttons ("Run now", "Open log").

Plugins are **data only**. Railside never loads code from a plugin (no bundles, no dylibs, no
JavaScript): one generic section reads the JSON and draws it. A broken plugin can't crash Railside,
and there's nothing to sign or notarize.

```
~/Library/Application Support/Railside/Plugins/
  backup-photos/
    manifest.json   written once, by hand (optional)
    status.json     rewritten by the script on every run
```

**Start from an example**: [examples/plugins](../examples/plugins) has ready-made plugins for Time
Machine, disk space, Capture One and Lightroom catalog backups, website uptime, GitHub Actions and
Homebrew, a one-line installer, and a 5-minute tutorial.

The folder name is the plugin id: lowercase letters, digits, `-` and `_`. Railside notices new,
changed and removed folders within about 2 seconds (it polls file dates; scripts never have to
notify it). Settings → Sections → Plugins → **Open folder** creates and opens the folder.

## status.json

```json
{
  "version": 1,
  "state": "error",
  "started_at": "2026-12-14T03:30:00+01:00",
  "finished_at": "2026-12-14T04:02:11+01:00",
  "summary": "312 new files · 7.8 TB free",
  "items": [
    { "label": "Library", "value": "46,838 photos, 312 new" },
    { "label": "Shared albums", "value": "1,961, 0 new" }
  ],
  "issues": [
    { "severity": "error", "message": "RAID not mounted",
      "fix": "Turn the RAID on and press Run now" }
  ]
}
```

| Field | | |
|---|---|---|
| `state` | required | `ok`, `warning`, `error` or `running`. Anything else shows as "no status". |
| `started_at`, `finished_at` | optional | ISO 8601 (with offset or `Z`, fractional seconds allowed) or Unix seconds. Leave `finished_at` out while running. |
| `summary` | optional | One line, shown under the state and in the tooltip. |
| `progress` | optional | `0…1`, only while `running`: fills the ring and a bar in the panel. |
| `items` | optional | Label/value pairs: what the run did. |
| `issues` | optional | `severity` (`error` — the default —, `warning`, `info`), `message`, and `fix`: how to solve it, in words. |

Texts are shown as written: write them in the language you want to read.

**Write it atomically** (temporary file + rename in the same folder) so Railside never reads half a
file. The easiest way is the CLI, which does that for you:

```sh
railside status backup-photos --state running
# … the backup …
railside status backup-photos --state ok \
  --summary "312 new files · 7.8 TB free" \
  --item "Library=46,838 photos, 312 new" \
  --item "Shared albums=1,961, 0 new"
# or
railside status backup-photos --state error \
  --error "RAID not mounted" --fix "Turn the RAID on and press Run now"
```

`started_at` is kept from the previous `running` status and `finished_at` defaults to now.
`railside status <id>` alone prints the current status, `railside plugins` lists every plugin with
its state. The CLI is `railside` with Homebrew, or `/Applications/Railside.app/Contents/Helpers/railside`.

Without the CLI, `jq -n … > status.json.tmp && mv status.json.tmp status.json` works too.

## manifest.json

```json
{
  "version": 1,
  "name": "Photo backup",
  "symbol": "photo.stack",
  "stale_after_hours": 192,
  "schedule": { "command": ["/bin/zsh", "{dir}/run.sh"], "every_minutes": 60 },
  "actions": [
    { "id": "run", "title": "Run now", "symbol": "play.fill",
      "command": ["/bin/zsh", "{dir}/run.sh"] },
    { "id": "log", "title": "Open log", "open": "~/Library/Logs/backup-photos.log" },
    { "id": "dest", "title": "Show backup", "reveal": "/Volumes/Photos/backup" }
  ]
}
```

| Field | |
|---|---|
| `name` | Section title. Defaults to the folder name. |
| `symbol` | [SF Symbol](https://developer.apple.com/sf-symbols/) for the ring and the panel. |
| `stale_after_hours` | No finished run for this long → orange, "No run for 9 d". A `running` status older than this → "the script may have stopped". This is how a scheduler that silently stopped becomes visible. |
| `settings` | Options the user edits in Settings → Plugins (see below), saved in `settings.json` next to the script. |
| `schedule` | A `command` Railside runs by itself every `every_minutes` (at least 1), once you allow it in the panel. It runs at launch if the last status is older than the interval, never twice at the same time, and waits while the plugin is `running`. |
| `actions` | Buttons in the panel, each with exactly one of `command`, `open`, `reveal`. `~/`, `{uid}` and `{dir}` (the plugin's folder) are expanded. `"confirm": true` asks for a second click every time. A button with the same command as the schedule shares its permission. |
| `id` | Optional; if present it must match the folder name. |

Actions are read **only from the manifest**: `status.json` can never add or change them.

## Settings

Users shouldn't have to edit a script to add a website or pick a folder. Declare the options in the
manifest and Railside shows a form (Settings → Plugins → *plugin* → **Settings**, or the
**Settings** button in the plugin's panel). **Save and check now** writes `settings.json` and runs
the schedule again, so the result shows up right away.

```json
"settings": [
  { "key": "URLS", "title": "Websites", "type": "list", "placeholder": "https://example.com" },
  { "key": "SLOW_SECONDS", "title": "Slow above (seconds)", "type": "number", "default": 3 },
  { "key": "CATALOGS", "title": "Catalog folders", "type": "folders", "default": ["~/Pictures"] },
  { "key": "NOTIFY", "title": "Also warn on slow sites", "type": "toggle", "default": true }
]
```

| `type` | Control | In the script |
|---|---|---|
| `text` | text field | `$KEY` |
| `number` | number field | `$KEY` (`3`, `2.5`) |
| `toggle` | switch | `$KEY` is `1` or `0` |
| `list` | rows with **Add** / − | `$KEY` is an array |
| `folder` | **Choose…** (`~` expands) | `$KEY` |
| `folders` | **Add folder…** | `$KEY` is an array |

`key` is an uppercase shell name (`URLS`, `MAX_DAYS`). Names the shell, the loader or an interpreter
react to (`PATH`, `HOME`, `ZDOTDIR`, `BASH_ENV`, `NODE_OPTIONS`, `PYTHONPATH`, anything starting with
`LD_`, `DYLD_`, `GIT_`, `LC_`, `XDG_`, `RAILSIDE_`…) are ignored.
`title` is required; `help`, `placeholder` and `default` are optional. The script reads its settings
with one line, which works however it's started (Railside, a terminal, cron):

```zsh
eval "$(railside settings my-plugin)"     # URLS=(…) SLOW_SECONDS=3 …
for url in $URLS; do …; done
```

`railside settings my-plugin --json` prints them as JSON, and commands started by Railside also get
each setting as an environment variable (lists joined by newlines), for scripts in other languages.
Settings are data, not code: changing them never revokes a command's permission, and updates from
the catalog keep them.

## How Railside shows it

- **Ring**: green (ok), orange (warning or stale), red (error), blue (running, filled by `progress`),
  grey (no status yet). The label is the age of the last run (`5h`, `3d`) or the progress (`45%`);
  the badge is the number of `error` issues. Hover for the summary and the date of the last run.
- **Panel**: state, summary, last run and duration, then issues with their fix, details, actions.
- **Notifications**: one when a plugin turns red or goes stale (the rail may be auto-hidden), not
  repeated until the state changes again. Clicking it opens the plugin's panel.
- **Sections**: plugins appear in Settings → Sections like any other section, and can be moved,
  hidden or joined. The first plugin gets its own ring, later ones join it as tabs (so plugins don't
  make the rail grow). A plugin whose folder is missing keeps its place, marked "(missing)", until
  it's back.

## Commands and safety

A plugin folder can ask Railside to run things, so:

- **Commands** run with `Process`, as an executable path plus arguments: **no shell**, no
  interpolation. The first time, the panel shows the full command and asks **Allow and run**. The
  permission is tied to the plugin, to the exact command **and to the plugin's code** (a hash of
  every file in its folder, hidden ones included, except `manifest.json`, `status.json`,
  `settings.json` and logs): renaming the button keeps it, changing the command or editing `run.sh`
  asks again. Opening a file of the plugin (`{dir}/…`) is tied to its code the same way. Settings → Sections → Plugins → **Revoke all** forgets every permission.
- **Commands run detached.** Railside starts them and doesn't wait: no timeout, so a 30-minute
  backup is never killed. The result comes back through `status.json` (`running` → `ok`/`error`).
  While the plugin is `running`, command buttons are disabled. Output goes to
  `~/Library/Logs/Railside/plugin-<id>-<action>.log`; a non-zero exit shows an error with
  **Open log**. Commands get `RAILSIDE_PLUGIN_ID` and `RAILSIDE_PLUGIN_DIR` in their environment,
  and `/opt/homebrew/bin` in `PATH`.
- **Why Railside runs the schedule** (instead of launchd or cron): macOS privacy protections
  apply to whoever starts a script. A LaunchAgent running `/bin/zsh` gets "Operation not permitted"
  on external disks, the Photos library or Documents, silently. A script started by Railside runs
  as Railside's child, so macOS asks *once* ("Railside would like to access files on a removable
  volume") and every plugin works. Railside is ad-hoc signed, so macOS may ask again after an update.
- A job that already has its own scheduler (a LaunchAgent, a backup tool) can keep it and just
  write `status.json`; its "Run now" button can start it the same way:
  `["/bin/launchctl", "kickstart", "gui/{uid}/<label>"]`.
- **`open`** is allowed without asking only for `http(s)` links, plain folders and documents that
  can't run code (text, logs, JSON, images, PDF, audio, video). Apps, scripts, `.command` files,
  packages and other URL schemes need the same permission as a command. **`reveal`** (show in
  Finder) never runs anything and needs no permission.

## Example: a weekly backup script

```zsh
#!/bin/zsh
RAILSIDE=/opt/homebrew/bin/railside   # or /Applications/Railside.app/Contents/Helpers/railside
$RAILSIDE status backup-photos --state running --quiet

if [ ! -d /Volumes/Photos ]; then
  $RAILSIDE status backup-photos --state error --quiet \
    --error "Backup disk not connected" --fix "Connect the Photos disk and press Run now"
  exit 1
fi

# … copy …

$RAILSIDE status backup-photos --state ok --quiet \
  --summary "$new new photos" --item "Library=$total photos" --item "Free space=$free"
```

## The catalog

Settings → Plugins lists the plugins in
[`examples/plugins/index.json`](../examples/plugins/index.json) (fetched from GitHub only while that
page is open), installs one with a click, and shows **Update** when a new version is published. The
index carries the SHA-256 of every file: a download that doesn't match installs nothing. Installed
plugins keep a hidden `.catalog.json` with those hashes, so Railside can tell an update from your
own edits. How to publish one: [Add yours to the catalog](../examples/plugins/README.md#add-yours-to-the-catalog).

`RAILSIDE_CATALOG_URL` points Railside and the CLI at another `index.json` (a fork, or a local
`file://` path while developing).

## Not in scope (yet)

Plugins with custom UI, code loaded at runtime, a marketplace, polling remote URLs (a future
`status_url` field could cover it).
