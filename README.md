# pomelo

A git-aware Pomodoro focus timer for the terminal. `pomelo` runs a
Pomodoro-style focus timer, automatically detects the git branch you're
working on, and logs focus time against that branch — and, optionally, a
freeform task label — so you can see where your focus time actually went.

Inspired by [pomelo_remake](https://github.com/eskimetalci/pomelo_remake), a
Pomodoro/task-manager app for iOS/Android. `pomelo` is a from-scratch,
dev-focused rewrite: it reuses that app's timer phase logic, presets, and
time-log data shape, but adds the thing the app never had — automatic git
branch attribution — and drops its task-management UI in favor of a single
freeform label per session.

## Install

```sh
brew install eskimetalci/pomelo/pomelo
```

(macOS only — the Reminders integration relies on macOS's Reminders app.)

## Usage

```sh
# Start a 25/5/15 "classic" Pomodoro in the current repo, logging against
# the current branch and an optional task label.
pomelo start "fix login bug"

# Pick a task from your incomplete macOS Reminders instead.
pomelo start --reminder

# Use a different preset, or override individual durations (minutes).
pomelo start --preset deepWork
pomelo start --focus 50 --short-break 10 --long-break 30 --cycle 3

# Control a running session from any terminal.
pomelo status
pomelo pause
pomelo resume
pomelo switch "reviewing PR #42"   # keep the branch, change the task
pomelo skip                        # force-advance to the next phase
pomelo stop                        # end the session and log the final segment

# See where your focus time went.
pomelo stats            # today, by default
pomelo stats week
pomelo stats month --by branch
pomelo stats today --repo pomelo-cli
```

While `pomelo start` is running in its owning terminal: `space` toggles
pause/resume, `n` skips to the next phase, `q` (or Ctrl-C) stops.

### Presets

| Preset     | Focus | Short break | Long break | Cycle |
|------------|------:|------------:|-----------:|------:|
| `classic`  |   25m |          5m |        15m |     4 |
| `deepWork` |   50m |         10m |        30m |     3 |
| `sprint`   |   15m |          5m |        15m |     5 |
| `beginner` |   15m |          8m |        20m |     3 |
| `hardcore` |   90m |         15m |        30m |     2 |

```sh
pomelo presets                       # list all presets
pomelo config set default_preset deepWork
pomelo config edit                   # open config.yaml in $EDITOR
```

### Reminders

```sh
pomelo reminders list        # see incomplete reminders
pomelo start --reminder      # start a session against one of them
```

When a session started with `--reminder` is stopped, the tied reminder is
marked complete automatically (configurable via `pomelo config set
reminders.complete_on_session_end false`). The first use will prompt macOS
for Automation access — grant it under System Settings > Privacy &
Security > Automation.

## How it works

- **Timer**: a Pomodoro phase state machine (focus → short break → …→ long
  break every `cycle` focus phases), running in the foreground of the
  terminal that started it, with a live countdown.
- **Control plane**: `pomelo start` opens a Unix domain socket so
  `pause`/`resume`/`skip`/`switch`/`stop` work from any other terminal;
  `pomelo status` reads a small state file directly (no IPC needed for a
  read-only check).
- **Branch detection**: shells out to `git` to resolve the repo root and
  current branch (handling worktrees and detached HEAD) — no repo found
  just means the session logs without branch attribution.
- **Storage**: SQLite (`~/Library/Application Support/pomelo/pomelo.db`).
  Every completed, contiguous span of active time is one `segments` row,
  tagged with an optional task and an optional branch — switching tasks
  mid-session (or pausing/resuming) closes one segment and opens another,
  so stats stay accurate down to the second.

### Known limitation (v1)

`pomelo start` runs in the foreground of one terminal tab. Closing that
terminal tab (not just backgrounding it) sends `SIGHUP`, which pomelo
treats as a stop signal on a best-effort basis — but if the terminal kills
the whole process group before the handler runs, the in-flight segment's
last few seconds can be lost. Already-completed segments are never
affected; they're written to SQLite as each one closes.

## Development

```sh
go build ./...
go vet ./...
go test ./...

goreleaser build --snapshot --clean   # build a local universal darwin binary
```

## License

MIT — see [LICENSE](LICENSE).
