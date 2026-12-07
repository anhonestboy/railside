# Contributing to Railside

Thanks for helping! Railside is a small, native macOS app; the bar for changes is "fast, quiet,
and pleasant to look at".

## Getting started

```sh
git clone https://github.com/anhonestboy/railside && cd railside
swift build && swift test
RAILSIDE_OPEN=dev swift run Railside
```

You need macOS 14+ and Xcode 16+. Grant your terminal Screen Recording if you want to run
`scripts/screenshots.swift`.

## Ground rules

- **Data in `RailsideCore`, views in `RailsideUI`.** Core has no UI imports and is covered by
  tests (`Tests/RailsideCoreTests`). New parsing or detection logic comes with tests.
- **One sample per tick.** New system readers go into `SystemSampler`, not into views.
- **Motion:** only scoped animations from `Motion` (`.animation(_:value:)`); never a global
  `withAnimation`. Nothing should slide when data refreshes. Check with `RAILSIDE_DEMO=1`.
- **No text captions on the rail.** Details go in the gauge tooltip.
- **Strings:** wrap user-visible text in `L("English text")`, add the Italian translation to
  `Resources/it.lproj/Localizable.strings`, and make sure `python3 scripts/check-l10n.py it` passes.
- **Privacy:** no network access besides the update check, no telemetry. Don't persist anything sensitive (the clipboard
  history stays in memory on purpose).
- **Safety:** only ever signal processes owned by the current user (`ProcessKiller` enforces it).
- Zero compiler warnings (`swift build -c release`).

## Adding a section

See "Writing a section" in the [README](README.md#writing-a-section).

## Pull requests

- Keep PRs focused; describe what changed and how you tested it.
- Include a screenshot or short recording for visual changes.
- CI must be green (`swift build`, `swift test`, bundle build).

By contributing you agree that your contributions are licensed under the MIT License and that you
follow the [Code of Conduct](CODE_OF_CONDUCT.md).
