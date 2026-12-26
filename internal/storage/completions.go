package storage

import (
	"fmt"
	"time"
)

// RecordFocusCompletion notes that a Pomodoro focus phase of the session
// ran to its end at completedAt.
func (d *DB) RecordFocusCompletion(sessionUID string, completedAt time.Time) error {
	_, err := d.conn.Exec(
		`INSERT INTO focus_completions (session_uid, completed_at) VALUES (?, ?)`,
		sessionUID, completedAt,
	)
	if err != nil {
		return fmt.Errorf("recording focus completion for session %q: %w", sessionUID, err)
	}
	return nil
}

// FocusCompletionsSince counts the focus phases that ran to their end at
// or after since.
func (d *DB) FocusCompletionsSince(since time.Time) (int, error) {
	var n int
	err := d.conn.QueryRow(
		`SELECT COUNT(*) FROM focus_completions WHERE completed_at >= ?`, since,
	).Scan(&n)
	if err != nil {
		return 0, fmt.Errorf("counting focus completions: %w", err)
	}
	return n, nil
}
