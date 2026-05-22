# Wiring up the Claude Code statusline

QuotaMeter reads Claude usage from `~/.claude/usage-status.json`. That file isn't shipped by Claude Code itself — you write it from your statusline script using the JSON that Claude Code already pipes in.

If you don't have a statusline script yet, the minimal one looks like this:

```sh
#!/bin/sh
# ~/.claude/statusline-command.sh
input=$(cat)

cache="$HOME/.claude/usage-status.json"
tmp="${cache}.$$"
if command -v jq >/dev/null 2>&1; then
  printf '%s' "$input" | jq -c '{
    updated_at: (now | floor),
    model: (.model.display_name // .model.id // null),
    context_window: {
      remaining_percentage: (.context_window.remaining_percentage // null)
    },
    rate_limits: {
      five_hour: {
        used_percentage: (.rate_limits.five_hour.used_percentage // null),
        resets_at: (.rate_limits.five_hour.resets_at // null)
      },
      seven_day: {
        used_percentage: (.rate_limits.seven_day.used_percentage // null),
        resets_at: (.rate_limits.seven_day.resets_at // null)
      }
    }
  }' > "$tmp" 2>/dev/null && mv "$tmp" "$cache" || rm -f "$tmp"
fi

# Optionally print something to the statusline:
printf '%s' "$input" | jq -r '"\(.model.display_name) ctx \(.context_window.remaining_percentage)%"'
```

Then wire it up in `~/.claude/settings.json`:

```json
{
  "statusLine": {
    "type": "command",
    "command": "sh /Users/YOU/.claude/statusline-command.sh"
  }
}
```

Claude Code re-runs the script on every redraw, so the cache refreshes naturally while Claude Code is open. When Claude Code is closed, the file just goes stale — QuotaMeter will flag it as `Stale` after 6h.

## What QuotaMeter expects in the JSON

Only these fields are read:

- `updated_at` — unix seconds (number)
- `model` — string (optional, shown in the dropdown)
- `rate_limits.five_hour.used_percentage` — 0–100 (number)
- `rate_limits.five_hour.resets_at` — unix seconds (number)
- `rate_limits.seven_day.used_percentage` — 0–100 (number)
- `rate_limits.seven_day.resets_at` — unix seconds (number)

Anything else is ignored. Auth tokens are not read.
