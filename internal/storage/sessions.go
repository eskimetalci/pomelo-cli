package storage

import (
	"fmt"
	"time"
)

// NewSessionParams captures the fields needed to open a session row.
type NewSessionParams struct {
	SessionUID        string
	PresetName        string
	FocusMinutes      int
	ShortBreakMinutes int
	LongBreakMinutes  int
	CycleLength       int
	StartedAt         time.Time
}

// CreateSession inserts a new session row with status 'running'.
func (d *DB) CreateSession(p NewSessionParams) error {
	_, err := d.conn.Exec(
		`INSERT INTO sessions
			(session_uid, preset_name, focus_minutes, short_break_minutes,
			 long_break_minutes, cycle_length, started_at, status)
		 VALUES (?, ?, ?, ?, ?, ?, ?, 'running')`,
		p.SessionUID, p.PresetName, p.FocusMinutes, p.ShortBreakMinutes,
		p.LongBreakMinutes, p.CycleLength, p.StartedAt,
	)
	if err != nil {
		return fmt.Errorf("creating session %q: %w", p.SessionUID, err)
	}
	return nil
}

// EndSession closes out a session with a final status ("completed" or
// "stopped").
func (d *DB) EndSession(sessionUID string, endedAt time.Time, status string) error {
	_, err := d.conn.Exec(
		`UPDATE sessions SET ended_at = ?, status = ? WHERE session_uid = ?`,
		endedAt, status, sessionUID,
	)
	if err != nil {
		return fmt.Errorf("ending session %q: %w", sessionUID, err)
	}
	return nil
}
