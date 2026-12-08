# Plugin examples

Ready-made [status plugins](../../docs/plugins.md): small scripts that check something on a
schedule and show the result on Railside's rail. Each one is a folder with a `run.sh` (the check)
and a `manifest.json` (name, icon, buttons). They're plain zsh: read them, change them, copy them.

| | Example | What it watches | Runs every |
|---|---|---|---|
| <img src="../../docs/screenshots/plugins/photos.png" width="160"> | *(case study below)* | A weekly iCloud Photos export to an external disk | weekly |
| <img src="../../docs/screenshots/plugins/capture-one.png" width="160"> | [`capture-one-backups`](capture-one-backups/run.sh) | Every Capture One catalog: Capture One's own backups and your clone/sync copy | 6 h |
| <img src="../../docs/screenshots/plugins/lightroom.png" width="160"> | [`lightroom-backups`](lightroom-backups/run.sh) | When your Lightroom Classic catalog was last backed up, how big the previews are | 6 h |
| <img src="../../docs/screenshots/plugins/disks.png" width="160"> | [`disk-space`](disk-space/run.sh) | Free space on every disk, and the disks that must be connected | 15 min |
| <img src="../../docs/screenshots/plugins/tm.png" width="160"> | [`time-machine`](time-machine/run.sh) | The last Time Machine backup; a "Back up now" button | 1 h |
| <img src="../../docs/screenshots/plugins/web.png" width="160"> | [`website-uptime`](website-uptime/run.sh) | Your sites: up, fast, HTTPS certificate days left | 5 min |
| <img src="../../docs/screenshots/plugins/github.png" width="160"> | [`github-actions`](github-actions/run.sh) | The latest workflow run of your repositories | 10 min |
| <img src="../../docs/screenshots/plugins/brew.png" width="160"> | [`homebrew`](homebrew/run.sh) | Outdated formulae and apps; an "Upgrade all" button | 6 h |

*Screenshots use example data.*

## Install one

```sh
curl -fsSL https://raw.githubusercontent.com/anhonestboy/railside/main/examples/plugins/install.sh | zsh -s -- disk-space
```

Replace `disk-space` with any example. A new ring appears at the bottom of the rail (more plugins
share it, as tabs). Open it and press **Allow and run**: from then on Railside runs the check on
its schedule. If the check reads an external disk, macOS asks once whether Railside may access it.

The installer only copies `manifest.json` and `run.sh` to
`~/Library/Application Support/Railside/Plugins/<name>/` — no LaunchAgents, nothing else. Settings
(which disks, which sites, which repositories) are at the top of the installed `run.sh`.
Reinstalling keeps your `run.sh`; `--force` replaces it. To remove a plugin:

```sh
curl -fsSL https://raw.githubusercontent.com/anhonestboy/railside/main/examples/plugins/install.sh | zsh -s -- --uninstall disk-space
```

From a clone: `zsh examples/plugins/install.sh disk-space`.

## Write your own in 5 minutes

Say you want a ring that turns red when your NAS isn't reachable.

**1. The check.** Any script that ends with `railside status`:

```zsh
#!/bin/zsh
# ~/Library/Application Support/Railside/Plugins/nas/run.sh
if ping -c 1 -t 2 nas.local >/dev/null 2>&1; then
  railside status nas --state ok --summary "nas.local is reachable"
else
  railside status nas --state error --summary "nas.local doesn't answer" \
    --error "The NAS is offline" --fix "Check that it's on and connected to the network"
fi
```

That's already a plugin: run it once and the ring appears. `railside status` writes
`status.json` next to the script (atomically), with `--item "Label=Value"` for details,
`--warning`/`--error` + `--fix` for problems, `--state running --progress 0.4` for long jobs.
If `railside` isn't in your `PATH` (DMG install), use
`/Applications/Railside.app/Contents/Helpers/railside`, or copy the "Railside plumbing" block from
any example: it finds the CLI of the running app.

**2. A name, an icon, buttons** (optional), in `manifest.json` next to it:

```json
{
  "name": "NAS",
  "symbol": "server.rack",
  "stale_after_hours": 1,
  "actions": [
    { "id": "open", "title": "Open DSM", "open": "http://nas.local:5000" },
    { "id": "check", "title": "Check now", "command": ["/bin/zsh", "{dir}/run.sh"] }
  ]
}
```

`stale_after_hours` turns the ring orange if the check itself stops running. The first time you
press a button that runs a command, Railside shows the exact command and asks for permission.

**3. A schedule.** Add one line to the manifest and Railside runs the script for you (after you
allow it once in the panel):

```json
"schedule": { "command": ["/bin/zsh", "{dir}/run.sh"], "every_minutes": 5 }
```

`{dir}` is the plugin's folder. Prefer this to launchd or cron: macOS blocks background jobs from
external disks and the Photos library without telling you, while Railside gets a one-time prompt.
Anything else can still write `status.json` — a backup tool's "run after" hook, a Shortcuts
automation, Hazel, a CI step on your Mac. Railside doesn't care who writes it.

## Case study: a weekly iCloud Photos backup

The plugin that started it. A zsh script exports the iCloud Photos library to an external disk
every Sunday with [osxphotos](https://github.com/RhetTbull/osxphotos) (incremental, originals +
edits + XMP, never deletes). Before Railside, a failure meant a notification nobody saw at 3:30 am.
Now the script reports as it goes:

```zsh
railside status backup-photos --state running --summary "Exporting from iCloud…"

if [ ! -d "$DEST" ]; then
  railside status backup-photos --state error --error "Archive disk not connected" \
    --fix "Connect it, turn it on and press Run now"
  exit 1
fi

out=$(osxphotos export "$DEST" --update --download-missing --use-photokit --sidecar XMP … 2>&1)
rc=$?
summary=$(print -r -- $out | grep '^Processed' | tail -1)        # osxphotos' own summary line
if (( rc != 0 )); then
  railside status backup-photos --state error --summary "$summary" \
    --error "osxphotos exited with code $rc" --fix "See ~/Dev/backup-foto/backup.log"
else
  railside status backup-photos --state ok --summary "$summary" --item "Destination=$DEST"
fi
```

With `"stale_after_hours": 192` in the manifest, the ring also turns orange if a Sunday is
skipped — the failure mode that no script can report about itself.

## More ideas

Anything a script can check can be a ring:

- **Photographers**: an [Immich](https://immich.app) server (`curl -H "x-api-key: $KEY" $URL/api/server/statistics`
  for photos/videos/usage, `/api/jobs` for failed jobs), Backblaze or rclone uploads (parse the
  last log line), an SD card import folder that isn't empty, Capture One session backups, free
  space on the scratch disk.
- **Developers**: Docker containers that exited (`docker ps -a --filter status=exited`), a staging
  deploy, Postgres replication lag, an npm package's weekly downloads, open PRs waiting for your
  review (`gh pr list --search review-requested:@me`), Sentry issues.
- **Everyone**: a domain about to expire (`whois`), a battery health check, a cron job you rely on,
  the UPS status (`pmset -g ps`), the 3-2-1 rule for your important folders.

Plugins are only JSON: they can't break Railside, and they're easy to share. If you write one
that others could use, open a pull request to add it here.
