package storage

import (
	"database/sql"
	"fmt"
	"time"
)

// NewSegmentParams captures the fields needed to log a completed segment.
// TaskID and BranchID are both independently optional: a segment can be
// logged against a task, a branch, both, or neither.
type NewSegmentParams struct {
	SessionUID      string
	TaskID          *int64
	BranchID        *int64
	Phase           string
	CycleNumber     int
	StartedAt       time.Time
	EndedAt         time.Time
	DurationSeconds int
}

// CreateSegment inserts one logged segment.
func (d *DB) CreateSegment(p NewSegmentParams) error {
	_, err := d.conn.Exec(
		`INSERT INTO segments
			(session_uid, task_id, branch_id, phase, cycle_number,
			 started_at, ended_at, duration_seconds)
		 VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
		p.SessionUID, nullableInt64(p.TaskID), nullableInt64(p.BranchID),
		p.Phase, p.CycleNumber, p.StartedAt, p.EndedAt, p.DurationSeconds,
	)
	if err != nil {
		return fmt.Errorf("creating segment for session %q: %w", p.SessionUID, err)
	}
	return nil
}

func nullableInt64(v *int64) any {
	if v == nil {
		return nil
	}
	return *v
}

// FocusSegmentRecord is a denormalized focus-phase segment used for stats
// aggregation.
type FocusSegmentRecord struct {
	SessionUID      string
	TaskName        sql.NullString
	RepoName        sql.NullString
	BranchName      sql.NullString
	StartedAt       time.Time
	DurationSeconds int
}

// FocusSegmentsSince returns every focus-phase segment started at or after
// since, joined with its task/branch/repo names for stats aggregation.
func (d *DB) FocusSegmentsSince(since time.Time) ([]FocusSegmentRecord, error) {
	rows, err := d.conn.Query(`
		SELECT s.session_uid, t.name, r.name, b.name, s.started_at, s.duration_seconds
		FROM segments s
		LEFT JOIN tasks t ON t.id = s.task_id
		LEFT JOIN branches b ON b.id = s.branch_id
		LEFT JOIN repos r ON r.id = b.repo_id
		WHERE s.phase = 'focus' AND s.started_at >= ?
		ORDER BY s.started_at ASC
	`, since)
	if err != nil {
		return nil, fmt.Errorf("querying focus segments: %w", err)
	}
	defer rows.Close()

	var out []FocusSegmentRecord
	for rows.Next() {
		var rec FocusSegmentRecord
		if err := rows.Scan(&rec.SessionUID, &rec.TaskName, &rec.RepoName, &rec.BranchName, &rec.StartedAt, &rec.DurationSeconds); err != nil {
			return nil, fmt.Errorf("scanning focus segment: %w", err)
		}
		out = append(out, rec)
	}
	return out, rows.Err()
}
