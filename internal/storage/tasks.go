package storage

import (
	"database/sql"
	"fmt"
	"strings"
)

func normalizeTaskName(name string) string {
	return strings.ToLower(strings.TrimSpace(name))
}

// GetOrCreateTask returns the id of the task matching name
// (case-insensitively), creating it if it doesn't already exist. If
// reminderID is non-empty and the task is newly created, it's stored
// alongside so the reminder can later be completed by persistent id.
func (d *DB) GetOrCreateTask(name string, reminderID string) (int64, error) {
	normalized := normalizeTaskName(name)

	var id int64
	err := d.conn.QueryRow(
		`SELECT id FROM tasks WHERE name_normalized = ?`, normalized,
	).Scan(&id)
	if err == nil {
		return id, nil
	}

	var reminderIDArg any
	if reminderID != "" {
		reminderIDArg = reminderID
	}

	res, err := d.conn.Exec(
		`INSERT INTO tasks (name, name_normalized, reminder_id) VALUES (?, ?, ?)`,
		name, normalized, reminderIDArg,
	)
	if err != nil {
		return 0, fmt.Errorf("creating task %q: %w", name, err)
	}
	return res.LastInsertId()
}

// Task is a row from the tasks table.
type Task struct {
	ID         int64
	Name       string
	ReminderID sql.NullString
}

// TaskByID fetches a task by id.
func (d *DB) TaskByID(id int64) (Task, error) {
	var t Task
	err := d.conn.QueryRow(
		`SELECT id, name, reminder_id FROM tasks WHERE id = ?`, id,
	).Scan(&t.ID, &t.Name, &t.ReminderID)
	if err != nil {
		return Task{}, fmt.Errorf("fetching task %d: %w", id, err)
	}
	return t, nil
}
