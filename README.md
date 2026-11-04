# Claude Statusline

A two-row status line for Claude Code, styled as pastel pills for light terminals.

## Preview

```text
( Opus 5.5 ▸ max ▸ .claude ▸  main +3 )
( ctx ━━━━━━━━━━ 42% 420k/1M ▸ cache 16:41 ▸ ≈$1.30 ▸ 18m10s api 54% ▸ 16:38 v2.1.312 )
```

- Row 1: model, reasoning effort, current directory, Git branch. The branch pill turns orange when there are uncommitted changes.
- Row 2: context bar, prompt cache expiry, estimated cost, elapsed time with API wait ratio, local time and Claude Code version.
- The context pill is green below 60%, orange from 60% to 80%, and red at 80% and above with a bold percentage.
- The cache time turns orange in the last minute and the pill shows `cache cold` once it has expired.
- Cost is an estimate at Anthropic list price (`≈`), not what a third-party gateway bills.

## Requirements

- Claude Code with `statusLine` command support
- Bash 3.2+ and jq
- Git, for branch and dirty-state display
- A truecolor terminal. The rounded caps and arrows are Powerline glyphs (U+E0B0, U+E0B4, U+E0B6, U+E0A0); terminals such as Ghostty draw them natively, others need a Nerd Font
- macOS `date -r` for the cache expiry time

## Install

```bash
git clone https://github.com/zerovane/claude-statusline.git
cd claude-statusline
./install.sh
```

If your Claude settings are not already configured, add this block to `~/.claude/settings.json`:

```json
{
  "statusLine": {
    "type": "command",
    "command": "/Users/YOU/.claude/statusline.sh",
    "padding": 0
  }
}
```

Replace `/Users/YOU` with your home directory.

## Test

```bash
./test.sh
```

You can preview a sample manually:

```bash
./statusline.sh < samples/normal.json
```

## License

MIT
