---
name: mac-tidy
description: >-
  Frees disk space on a Mac safely and keeps it free on a weekly schedule. Combines each
  package manager's own prune command (Homebrew, uv, npm, pnpm, Docker build cache) with
  Mole (tw93/Mole) for caches, logs and app leftovers, and installs a launchd job that runs
  the safe part every week. Use when a Mac is low on storage, when the user asks to clean
  up, free space, clear caches, or find out what is eating the disk, or to set up a
  recurring cleanup. macOS only.
license: MIT
compatibility: macOS with bash. Mole (brew install mole) is recommended; every tool is optional.
metadata:
  author: fas89 <50082482+fas89@users.noreply.github.com>
---

# mac-tidy

Reclaim space with tools that already know what is safe to delete, in three tiers. Each tier
asks for more trust than the one before. Never skip ahead.

| Tier | What | Who decides |
|---|---|---|
| 1. Prune | `scripts/tidy.sh`: each tool's own prune command, plus a Mole preview | Safe to run without asking; also what the schedule runs |
| 2. Mole clean | `mo clean`: caches, logs, app leftovers, **and it empties the Trash** | Ask first |
| 3. Big items | Docker data, model caches, project artifacts, old installers, large files | Report only; the user picks each item |

## Workflow

1. **Baseline.** Run `df -h ~` and `scripts/tidy.sh --dry-run`. If `~/Library/Logs/mac-tidy/`
   exists, read the newest `run-*.log` to see what the schedule did last.
2. **Tier 1.** Run `scripts/tidy.sh --no-notify`. It prints the space freed and Mole's
   estimate. Relay one line, not the log.
3. **Tier 2.** Show the top lines of `~/Library/Logs/mac-tidy/mole-preview.txt` (or run
   `mo clean --dry-run`). Say plainly that `mo clean` empties the Trash. On a yes, run
   `mo clean </dev/null`. Mole cleans system caches only with sudo. Do not handle the
   password: tell the user to run `sudo -v && mo clean` in their own terminal for that part.
4. **Tier 3.** List candidates with size and what rebuilding costs; delete nothing yourself:
   - Mole's "Large files" section from the preview (Docker Desktop data, pnpm store,
     Hugging Face cache).
   - `docker system df`. Offer `docker image prune -a` or `docker builder prune -a` only
     after naming what goes. Never `docker volume prune` or `docker system prune --volumes`:
     volumes hold databases.
   - `mo purge --dry-run` (`node_modules`, `target`, `.venv` in old projects), and
     `mo installer --dry-run` (forgotten `.dmg` and `.pkg` files).
   - `mo analyze` is interactive: suggest the user run it in a terminal to explore.
5. **Schedule.** Offer `scripts/schedule.sh install` (Sunday 10:00 by default;
   `--day`, `--hour`). Only add `--full` if the user wants `mo clean` unattended and accepts
   that the Trash is emptied every week. `schedule.sh status` shows the last run.
6. **Verify.** `df -h ~` again; report before, after, and what is left to decide.

## Rules

- Never delete documents, photos, Downloads, messages, mail, credentials, databases or app
  settings to raise the number. Report them; the user decides.
- Never run `rm -rf` on a glob or a broad cache root. Use the owning tool's command or Mole.
- Never empty the Trash without a yes in this conversation.
- A process that is still writing (a running test suite, a build, a container) refills what
  you free. If free space drops between readings, find the writer before cleaning more.
- Scheduled runs must stay tier 1 unless the user chose `--full`.

## Going further

For forensic cases (APFS clones and snapshots, Chromium `code_sign_clone` folders, tracing
what is filling the disk right now), the `macos-cleaner` skill in
[daymade/claude-code-skills](https://github.com/daymade/claude-code-skills) goes deeper.
For build leftovers across many projects, [npkill](https://github.com/voidcosmos/npkill)
and [kondo](https://github.com/tbillington/kondo) are good companions.
