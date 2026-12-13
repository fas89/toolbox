# mac-tidy

Keep a Mac's disk from filling up, without a paid cleaner app and without deleting
anything you care about.

It doesn't add a new cleaner. It runs the tools that already know what is safe to
delete: Homebrew, uv, npm, pnpm and Docker each prune their own caches, and
[Mole](https://github.com/tw93/Mole) handles caches, logs and leftovers from apps
you've removed. A weekly schedule keeps it that way, and an agent skill handles the
bigger decisions with you.

## Five-minute setup (no AI agent needed)

```bash
brew install mole                       # recommended; everything else is optional
git clone https://github.com/fas89/toolbox
cd toolbox/skills/mac-tidy
./scripts/tidy.sh --dry-run             # see what it would do
./scripts/tidy.sh                       # do it once
./scripts/schedule.sh install           # every Sunday at 10:00
```

Each run sends a notification like this:

> Freed 2.4 GB, 61.3 GB free. Mole could free more (15.7 GB · 4597 items): run mo clean.

Then run `mo clean` yourself when you're ready. It empties the Trash, so the schedule
doesn't run it unless you ask with `schedule.sh install --full`.

```bash
./scripts/schedule.sh status            # loaded? last run?
./scripts/schedule.sh run               # run the scheduled job now
./scripts/schedule.sh install --day 3 --hour 20   # Wednesdays at 20:00 instead
./scripts/schedule.sh uninstall         # remove it (logs stay)
```

Logs are in `~/Library/Logs/mac-tidy/`. A Mac that is asleep at the scheduled time runs
the job when it wakes.

## What runs, and what never does

| Step | Command | Removes |
|---|---|---|
| Homebrew | `brew cleanup --prune=30` | old versions and downloads older than 30 days |
| uv | `uv cache prune` | unused cache entries |
| npm | `npm cache verify` | garbage in the npm cache |
| pnpm | `pnpm store prune` | packages no project references |
| Docker | `docker builder prune -f --filter until=168h`, `docker image prune -f` | build cache unused for 7 days, untagged images |
| Mole | `mo clean --dry-run` | nothing: preview only (`--full` runs `mo clean`) |

A tool that isn't installed is skipped. Never touched: your files, Downloads, the Trash
(unless `--full`), Docker volumes, tagged images, app settings.

## With an AI agent

The `SKILL.md` teaches an agent (Claude Code, Codex, Cursor, Gemini CLI and others) to
go through three tiers with you: safe prunes, then `mo clean` after asking, then a
report of the big items (Docker data, model caches, old projects, installers) for you
to choose from. It never deletes those on its own.

Claude Code:

```
/plugin marketplace add fas89/toolbox
/plugin install mac-tidy@fas89
```

Then ask "my disk is full" or "set up a weekly cleanup".

Any other agent: `npx skills add fas89/toolbox --skill mac-tidy`

## Credits

Built on [Mole](https://github.com/tw93/Mole) (GPL-3.0, called as a command, not
bundled). The tier idea and safety rules borrow from the `macos-cleaner` skill in
[daymade/claude-code-skills](https://github.com/daymade/claude-code-skills) and
`disk-cleanup` in [glebis/claude-skills](https://github.com/glebis/claude-skills),
both MIT.
