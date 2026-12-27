# pomelo

A git-aware Pomodoro focus timer for the terminal. `pomelo` runs a
Pomodoro-style focus timer, automatically detects the git branch you're
working on, and logs focus time against that branch — and, optionally, a
freeform task label — so you can see where your focus time actually went.

Inspired by [Pomelo](https://pomelo.meloflow.dev), a
Pomodoro/task-manager app for iOS/Android. `pomelo` is a
dev-focused take on it: it reuses that app's timer phase logic, presets, and
time-log data shape, but adds the thing the app never had — automatic git
branch attribution — and drops its task-management UI in favor of a single
freeform label per session. The shared timer is a Dart package of its own,
[`pomelo_core`](packages/pomelo_core).

## Install

```sh
brew install eskimetalci/pomelo/pomelo
```

(macOS only — the Reminders integration relies on macOS's Reminders app.)

## Usage

Type `pomelo` in the folder you are working in. It opens a menu on the whole
terminal:

- **New session** picks a timer and a task, and starts it.
- **Load session** goes on with one you stopped, or that was cut off: the
  same phase, time left, place in the cycle, task and branch.
- **Stats** and **Settings** are what the commands below show and change.

Arrow keys choose and change, enter selects, esc goes back. Set `NO_COLOR` to
do without colors.

Everything works as commands too:

```sh
# Start a 25/5/15 "classic" Pomodoro in the current repo, logging against
# the current branch and an optional task label.
pomelo start "fix login bug"

# Pick a task from your incomplete macOS Reminders instead.
pomelo start --reminder

# Use a different preset, or override individual durations (minutes).
pomelo start --preset deepWork
pomelo start --focus 50 --short-break 10 --long-break 30 --cycle 3

# Count up instead, with no phases or breaks, for work that doesn't fit
# a fixed length.
pomelo start --free "untangle the sync code"

# Control a running session from any terminal.
pomelo status
pomelo pause
pomelo resume
pomelo switch "reviewing PR #42"   # keep the branch, change the task
pomelo skip                        # force-advance to the next phase
pomelo stop                        # end the session and log the final segment

# See where your focus time went (`st` works as a shorthand for `stats`).
pomelo stats            # today, by default
pomelo st week
pomelo stats month --by branch
pomelo stats today --repo pomelo-cli
```

While `pomelo start` is running in its owning terminal: `space` toggles
pause/resume, `n` skips to the next phase, `s` prints a quick "today"
stats summary inline without interrupting the timer, `q` (or Ctrl-C)
prompts to confirm before stopping (any key other than `y` cancels).
`pomelo stop` from another terminal skips the prompt and stops
immediately, since typing out the command is already a deliberate
action.

### Presets

| Preset     | Focus | Short break | Long break | Cycle |
|------------|------:|------------:|-----------:|------:|
| `classic`  |   25m |          5m |        15m |     4 |
| `deepWork` |   50m |         10m |        30m |     3 |
| `sprint`   |   15m |          2m |        15m |     5 |
| `beginner` |   15m |          8m |        20m |     3 |
| `hardcore` |   90m |         15m |        30m |     2 |

```sh
pomelo presets                       # list all presets
pomelo config set default_preset deepWork
pomelo config edit                   # open config.yaml in $EDITOR
```

### Free timer

```sh
pomelo start --free                    # counts up from 0:00 until you stop it
pomelo start --free --remind-after 90  # one notification after 90 minutes of focus
```

A free session has no phases, breaks or cycle, so `skip` and the preset
flags don't apply. Pause and resume work as usual, and paused time
doesn't count. A session that reaches 8 hours stops itself and logs up to
then, so a forgotten timer can't run on. In stats it counts as one session
and its time adds to focus time.

### Settings

`pomelo config set <key> <value>` changes these; `pomelo config edit` opens
the file.

| Key                         | Default | What it does |
|-----------------------------|---------|--------------|
| `auto_start_break`          | `true`  | Start the break as soon as a focus phase ends. |
| `auto_start_focus`          | `true`  | Start the next focus phase as soon as a break ends. |
| `long_break_enabled`        | `true`  | `false` makes every break a short one (`--no-long-break` for one session). |
| `keep_awake`                | `false` | Stop the Mac and its display from sleeping while a session runs (`--keep-awake` for one session). |
| `free.remind_after_minutes` | `0`     | In a free session, notify once after this many minutes. `0` is never. |

When a phase doesn't start by itself, press `n` or run `pomelo skip` to
go on. `auto_advance` from older config files still works and sets both
`auto_start` keys.

The position in the cycle carries through the day: if two focus phases
ran to their end this morning, the next `pomelo start` begins at cycle
3/4, so the long break comes when it should.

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
  so stats stay accurate. A stretch shorter than a minute isn't logged.
  Where a session got to is saved along with it, every minute and whenever
  something changes, for **Load session**.

### Known limitation (v1)

`pomelo start` runs in the foreground of one terminal tab. Closing that
terminal tab (not just backgrounding it) sends `SIGHUP`, which pomelo
treats as a stop signal: the time is logged and the session can be loaded
again. If pomelo is killed outright, or the power goes, it loses the last
minute at most.

## Development

```sh
dart pub get
dart run bin/pomelo.dart status
dart analyze
dart test

cd packages/pomelo_core               # the timer has its own tests
dart pub get
dart test
dart run build_runner build           # after changing a freezed class
```

`tool/package.sh 0.0.0` builds the archive a release has, for the machine it
runs on. It holds the program and the SQLite library it loads, so
`dart compile exe` won't do.

Pushing a tag such as `v0.2.0` releases it: the workflow builds for Apple
silicon and Intel, publishes both archives and updates the Homebrew formula.

## License

MIT — see [LICENSE](LICENSE).
