CREATE TABLE IF NOT EXISTS repos (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  path TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS branches (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  repo_id INTEGER NOT NULL REFERENCES repos(id),
  name TEXT NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE(repo_id, name)
);

CREATE TABLE IF NOT EXISTS tasks (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  name_normalized TEXT NOT NULL UNIQUE,
  reminder_id TEXT,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS sessions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  session_uid TEXT NOT NULL UNIQUE,
  preset_name TEXT NOT NULL,
  focus_minutes INTEGER NOT NULL,
  short_break_minutes INTEGER NOT NULL,
  long_break_minutes INTEGER NOT NULL,
  cycle_length INTEGER NOT NULL,
  started_at DATETIME NOT NULL,
  ended_at DATETIME,
  status TEXT NOT NULL DEFAULT 'running'
);

CREATE TABLE IF NOT EXISTS segments (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  session_uid TEXT NOT NULL REFERENCES sessions(session_uid),
  task_id INTEGER REFERENCES tasks(id),
  branch_id INTEGER REFERENCES branches(id),
  phase TEXT NOT NULL,
  cycle_number INTEGER NOT NULL,
  started_at DATETIME NOT NULL,
  ended_at DATETIME NOT NULL,
  duration_seconds INTEGER NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- One row per Pomodoro focus phase that ran to its end, so the position
-- in the cycle can carry over from one session to the next within a day.
CREATE TABLE IF NOT EXISTS focus_completions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  session_uid TEXT NOT NULL REFERENCES sessions(session_uid),
  completed_at DATETIME NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_focus_completions_at ON focus_completions(completed_at);
CREATE INDEX IF NOT EXISTS idx_segments_session ON segments(session_uid);
CREATE INDEX IF NOT EXISTS idx_segments_task    ON segments(task_id);
CREATE INDEX IF NOT EXISTS idx_segments_branch  ON segments(branch_id);
CREATE INDEX IF NOT EXISTS idx_segments_started ON segments(started_at);
