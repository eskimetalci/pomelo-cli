package storage

import (
	"path/filepath"
	"testing"
	"time"
)

func TestFocusCompletionsSince_CountsOnlyFromTheGivenTime(t *testing.T) {
	db, err := Open(filepath.Join(t.TempDir(), "pomelo.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()

	today := time.Date(2026, 6, 10, 0, 0, 0, 0, time.Local)
	if err := db.CreateSession(NewSessionParams{SessionUID: "s1", PresetName: "classic", CycleLength: 4, StartedAt: today}); err != nil {
		t.Fatal(err)
	}
	for _, at := range []time.Time{
		today.Add(-2 * time.Hour), // yesterday evening
		today.Add(9 * time.Hour),
		today.Add(10 * time.Hour),
	} {
		if err := db.RecordFocusCompletion("s1", at); err != nil {
			t.Fatal(err)
		}
	}

	got, err := db.FocusCompletionsSince(today)
	if err != nil {
		t.Fatal(err)
	}
	if got != 2 {
		t.Errorf("completions since midnight = %d, want 2", got)
	}
}
