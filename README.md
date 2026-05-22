# QuotaMeter

Native macOS menu bar app that shows your Codex and Claude Code quota usage at a glance.

```
[OpenAI logo] 76·39   [Anthropic logo] 24·61
```

Two numbers per source: **remaining %** of the 5-hour window and the 7-day window. Colors flip green → orange → red as you eat into your quota. Click for the full breakdown (used %, left %, reset countdown, health).

## How it reads your usage

The app polls two local files every 30 seconds. It does **not** call any API or read any auth tokens.

- **Codex**: `~/.codex/sessions/**/*.jsonl` — looks at the latest `token_count.rate_limits` event written by the Codex CLI.
- **Claude Code**: `~/.claude/usage-status.json` — a small JSON cache that the Claude Code statusline script writes on every redraw. See [`docs/claude-statusline.md`](docs/claude-statusline.md) for the snippet to drop into your statusline script.

Because the data comes from cache files those CLIs write, **percentages only refresh while the CLIs are actively running**. The reset countdown is live regardless (computed locally from the `resets_at` timestamp).

## Build

```sh
./scripts/build-app.sh
```

Produces `dist/QuotaMeter.app`.

## Run

```sh
./scripts/run-app.sh
```

## Start at login

```sh
./scripts/install-launch-agent.sh
```

Writes `~/Library/LaunchAgents/local.quota-meter.plist` and loads it.

To uninstall:

```sh
launchctl unload ~/Library/LaunchAgents/local.quota-meter.plist
rm ~/Library/LaunchAgents/local.quota-meter.plist
```

## Tests

```sh
swift test
```

## Project layout

```
Sources/UsageCore/        # parsers + data model (pure Swift, no AppKit)
Sources/UsageMenuBar/     # AppKit shell, NSStatusItem rendering
Tests/UsageCoreTests/     # swift-testing
scripts/                  # build, run, install-launch-agent
Resources/                # codex.png, claude.png (see Trademarks below)
```

## Trademarks

The icons in `Resources/codex.png` and `Resources/claude.png` are trademarks of OpenAI and Anthropic, respectively. They are included here solely to label the corresponding service in the app UI, which directly displays each provider's quota status. Trademarks remain the property of their respective owners; their inclusion in this repository does not imply endorsement, sponsorship, or affiliation.

If you fork this project for a different purpose, replace those PNGs with neutral icons.

## License

MIT. See [LICENSE](LICENSE).
