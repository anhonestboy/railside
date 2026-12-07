# Security policy

## Reporting a vulnerability

Please **don't open a public issue**. Use GitHub's private reporting instead:
[Report a vulnerability](https://github.com/anhonestboy/railside/security/advisories/new).
You'll get an answer within a few days.

## Scope and design notes

Railside runs unsandboxed with the current user's privileges (it is not distributed through the
App Store), so these properties matter:

- **No network.** Railside makes no network connections and sends no telemetry.
- **No root.** It never asks for elevated privileges. Processes of other users are not read.
- **Stopping processes** (`ProcessKiller`) only targets processes owned by the current user and
  never PID 1 or Railside itself.
- **Private APIs.** Temperatures use the private IOKit HID event system, fans/power the
  AppleSMC user client, read-only.
- **Clipboard history** is kept in memory only and skips pasteboard items marked
  `org.nspasteboard.ConcealedType` / `TransientType` (password managers).
- **Local data:** preferences in `~/Library/Preferences/dev.railside.Railside.plist`, notes in
  `~/Library/Application Support/Railside/notes.json`, shelf entries are file paths (no copies).

Only the latest release receives security fixes.
