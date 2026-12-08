# Security policy

## Reporting a vulnerability

Please **don't open a public issue**. Use GitHub's private reporting instead:
[Report a vulnerability](https://github.com/anhonestboy/railside/security/advisories/new).
You'll get an answer within a few days.

## Scope and design notes

Railside runs unsandboxed with the current user's privileges (it is not distributed through the
App Store), so these properties matter:

- **Network: update checks and the plugin catalog.** Railside sends no telemetry. It contacts
  GitHub to check for updates (the Sparkle appcast for DMG builds, the tap formula for Homebrew
  builds), once a day and not at all when automatic checks are off, and to load the plugin catalog
  only while Settings → Plugins is open. Plugins themselves may contact the services they monitor.
- **Plugins are data, and their commands need consent.** Railside never loads plugin code. A
  plugin's commands run without a shell, only after the user allowed that exact command, and the
  permission is tied to a hash of the plugin's files: changed code asks again. Catalog installs are
  verified against the SHA-256 checksums in `examples/plugins/index.json`; catalog plugins are
  reviewed before they're merged.
- **Updates are signed.** DMG/zip updates are verified by Sparkle with an EdDSA signature (public key
  in `Info.plist`, private key never leaves the maintainer's Keychain and the release workflow secret).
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
