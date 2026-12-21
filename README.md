# claude-statusline

A status line for [Claude Code](https://claude.com/claude-code) on macOS: model, context, limits and git at a glance, a block clock, and a pixel cat that acts out what Claude is doing.

```
● You (you@example.com) │ ~/projects/app                                       (cat)   ▀█  █▀█ ▄ █▀▀ ▀▀█
◈ Opus 5.5 │ ◆ high │ Context 23% ██░░░░░░░░░░ 46k╱200k │ Cache ◷ 52m                   █  ▀▀█ ▄ ▀▀█   █
Limits 5h 30% ███░░░┃░░░ ↺21:54 │ 7d 40% ████░┃░░░░ ↺Fri 07:17 │ $1.20 · 10m            ▀▀▀ ▀▀▀   ▀▀▀   ▀
⎇ main* ↑1 │ +120 -14 │ ✻ Office  ▐▛█▜▌ Claude ⠹                                        2026/12/21
```

- **Line 1:** account, session name, folder.
- **Line 2:** model, effort, context used, and how long the prompt cache stays warm.
- **Line 3:** 5-hour and 7-day limits with their reset times, session cost and duration. `┃` marks where even use of the limit would be: a bar past it runs out before the reset.
- **Line 4:** git branch, lines changed, and the agents running in the session.

The clock and the cat hide themselves when the terminal is too narrow.

## Requirements

- macOS
- A recent Claude Code (made with 2.1.352)
- `jq`
- A terminal with truecolor that draws Unicode 16 octant characters, such as [Ghostty](https://ghostty.org), for the cat
- For building the cat only: ImageMagick (`brew install imagemagick`) and `python3`

## Install

```
git clone https://github.com/thangstevebh/claude-statusline.git
cd claude-statusline
./install.sh
```

Then restart Claude Code. This installs everything but the cat; see below for that.

### Let Claude install it

Paste this into Claude Code:

```
Install the status line from https://github.com/thangstevebh/claude-statusline.
Clone it, read README.md and install.sh, then run ./install.sh.
If I have the "Cat 85+ Animations" pack in ~/Downloads, pass it with --cat.
Do not use --theme unless I ask. Tell me what changed in ~/.claude/settings.json
and where the backup is.
```

### The cat

The cat is drawn from [Cat 85+ Animations](https://bowpixel.itch.io/meow-cat-85-animation) by Bow.Pixel. The pack is free to use, but its terms do not allow redistribution, so it is not part of this repository. Download it from that page, then build the cat from the zip or the unpacked folder:

```
./install.sh --cat ~/Downloads/Cat_85_Animations.zip
```

[mods/office-map](mods/office-map/README.md) lists what the cat does and when.

### The theme

The colors match the light theme in `themes/claude-rose-dawn.json` (Rose Pine Dawn with Claude's accents). To switch Claude Code to it as well:

```
./install.sh --theme
```

## What the installer changes

- Copies files to `~/.claude/statusline/`, `~/.claude/mods/office-map/` and `~/.claude/themes/`.
- In `~/.claude/settings.json`, sets `statusLine` and adds the `office-map` mod to `env.CLAUDE_CODE_PLUGIN_DIRS`. `theme` changes only with `--theme`.
- First saves the previous versions in `~/.claude/statusline-backup-<time>/`.

Run it again after `git pull` to update. A cat that is already built stays.

## Uninstall

Remove `statusLine` and the `~/.claude/mods/office-map` entry from `~/.claude/settings.json`, then delete `~/.claude/statusline`, `~/.claude/mods/office-map` and `~/.claude/themes/claude-rose-dawn.json`. If you used `--theme`, pick another theme with `/config`.

## Privacy

The status line shows the name and email of the account you are signed in with, read from `~/.claude.json`. Keep that in mind when you share screenshots. The script makes no network requests.

## License

[MIT](LICENSE) for the code. The cat artwork belongs to Bow.Pixel and is not included.
