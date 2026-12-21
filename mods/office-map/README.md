# office-map

Writes the agents and subagents of the session to
`state/<session-id>.tsv` every two seconds (role, status, label per line).
`~/.claude/statusline/statusline.sh` reads that file and draws the Office line
and the cat. `main` is `running` while a turn or a background agent runs (the cat
walks), `completed` for 12 seconds after that (the cat eats), then `idle`.

It also drives the cat (`hooks/cat.ts`). The script marks the cat in its output
with the state it can see, and the mod picks the pose, swaps the frames up to
four times a second and walks the cat between the left column and the clock.
The first line that applies wins:

| When | The cat |
| --- | --- |
| A commit landed in the last 16 seconds | dances |
| The session just opened | climbs out of the ground |
| A tool failed | flinches |
| The conversation is being compacted | poops |
| Busy, but no tokens and no new tool call for 5 seconds | stays where it is and idles |
| Claude reads or searches | stalks, then pounces before it moves on |
| Claude edits files | digs |
| Claude runs Bash | runs |
| Only background agents run | pushes |
| Claude thinks or writes | walks |
| A turn just ended | runs back to the clock, then eats |
| The 5h or 7d limit is used up | lies flat |
| Context or a limit is at 80% or more | bristles |
| The prompt cache is cold | sleeps |
| Otherwise | sits, wags, tilts, rests, nods or shakes its head |

Each session gets one of the three cat colors, picked from its session id.

The frames come from `~/.claude/statusline/cat/frames-*.json`, written by the
`build.py` in that folder; reload the mod after running that. Without the mod the
cat stays in place and moves once a second.

The mod has no commands or panes of its own.

## Install

`install.sh` at the root of this repository copies the folder to
`~/.claude/mods/office-map/` and adds it to `CLAUDE_CODE_PLUGIN_DIRS` in
`~/.claude/settings.json`.
