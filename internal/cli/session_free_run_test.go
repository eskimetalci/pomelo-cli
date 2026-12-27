package cli

import (
	"database/sql"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/eskimetalci/pomelo-cli/internal/config"
	"github.com/eskimetalci/pomelo-cli/internal/paths"
	"github.com/eskimetalci/pomelo-cli/internal/storage"
	"github.com/eskimetalci/pomelo-cli/internal/timer"
)

// sessionFixture is a running session on a throwaway home directory and
// database, with notifications captured instead of sent.
type sessionFixture struct {
	*runningSession
	start     time.Time
	dbPath    string
	statePath string
	sent      []string
}

func newSessionFixture(t *testing.T, tc timer.Config, remindAfter time.Duration) *sessionFixture {
	t.Helper()
	t.Setenv("HOME", t.TempDir())

	f := &sessionFixture{
		start:  time.Date(2027, 1, 4, 9, 0, 0, 0, time.UTC),
		dbPath: filepath.Join(t.TempDir(), "pomelo.db"),
	}

	old := sendNotification
	sendNotification = func(_, message string) { f.sent = append(f.sent, message) }
	t.Cleanup(func() { sendNotification = old })

	db, err := storage.Open(f.dbPath)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { db.Close() })
	if err := db.CreateSession(storage.NewSessionParams{SessionUID: "sess-1", PresetName: "free", StartedAt: f.start}); err != nil {
		t.Fatal(err)
	}

	f.statePath, err = paths.StateFile()
	if err != nil {
		t.Fatal(err)
	}

	cfg := config.Default()
	cfg.Reminders.Enabled = false
	f.runningSession = &runningSession{
		db:               db,
		machine:          timer.NewMachine(tc, "sess-1", f.start),
		cfg:              cfg,
		presetName:       "free",
		segmentStartedAt: f.start,
		remindAfter:      remindAfter,
		done:             make(chan struct{}),
	}
	f.writeState(f.statePath)
	return f
}

func (f *sessionFixture) at(d time.Duration) time.Time { return f.start.Add(d) }

func TestFreeReminder_FiresOnceWhenFocusTimePasses(t *testing.T) {
	f := newSessionFixture(t, timer.FreeConfig(), 45*time.Minute)

	f.tickAt(f.at(44*time.Minute), f.statePath)
	if len(f.sent) != 0 {
		t.Fatalf("reminded early: %q", f.sent)
	}

	f.tickAt(f.at(45*time.Minute), f.statePath)
	f.tickAt(f.at(50*time.Minute), f.statePath)
	f.tickAt(f.at(2*time.Hour), f.statePath)
	if len(f.sent) != 1 || f.sent[0] != "You've been focusing for 45 minutes" {
		t.Errorf("sent = %q, want the one 45-minute reminder", f.sent)
	}
	if f.machine.Status != timer.StatusRunning {
		t.Errorf("Status = %v, want the timer still running", f.machine.Status)
	}
}

func TestFreeReminder_PausedTimeDoesNotCount(t *testing.T) {
	f := newSessionFixture(t, timer.FreeConfig(), 45*time.Minute)

	if err := f.machine.Pause(f.at(30 * time.Minute)); err != nil {
		t.Fatal(err)
	}
	f.tickAt(f.at(90*time.Minute), f.statePath)
	if len(f.sent) != 0 {
		t.Fatalf("reminded while paused: %q", f.sent)
	}

	if err := f.machine.Resume(f.at(90 * time.Minute)); err != nil {
		t.Fatal(err)
	}
	f.tickAt(f.at(104*time.Minute), f.statePath)
	if len(f.sent) != 0 {
		t.Fatalf("reminded after 44 focused minutes: %q", f.sent)
	}
	f.tickAt(f.at(105*time.Minute), f.statePath)
	if len(f.sent) != 1 {
		t.Errorf("sent = %q, want one reminder at 45 focused minutes", f.sent)
	}
}

func TestFreeReminder_OffWhenSetToZero(t *testing.T) {
	f := newSessionFixture(t, timer.FreeConfig(), 0)

	f.tickAt(f.at(3*time.Hour), f.statePath)
	if len(f.sent) != 0 {
		t.Errorf("sent = %q, want no reminder", f.sent)
	}
}

func TestFreeReminder_SilentWhenNotificationsAreOff(t *testing.T) {
	f := newSessionFixture(t, timer.FreeConfig(), 45*time.Minute)
	f.cfg.Notifications.Enabled = false

	f.tickAt(f.at(time.Hour), f.statePath)
	if len(f.sent) != 0 {
		t.Errorf("sent = %q, want nothing with notifications off", f.sent)
	}
}

func TestFreeCap_EndsTheSessionAndLogsEightHours(t *testing.T) {
	f := newSessionFixture(t, timer.FreeConfig(), 0)
	done := f.done

	f.tickAt(f.at(timer.FreeSessionCap-time.Second), f.statePath)
	select {
	case <-done:
		t.Fatal("ended before the cap")
	default:
	}

	// The tick arrives late; the session must still end at the cap.
	f.tickAt(f.at(timer.FreeSessionCap+10*time.Minute), f.statePath)
	select {
	case <-done:
	default:
		t.Fatal("run loop was not told to exit")
	}

	if want := []string{"Free session reached 8 hours and was stopped"}; len(f.sent) != 1 || f.sent[0] != want[0] {
		t.Errorf("sent = %q, want %q", f.sent, want)
	}

	segments, err := f.db.FocusSegmentsSince(f.start)
	if err != nil {
		t.Fatal(err)
	}
	if len(segments) != 1 || segments[0].DurationSeconds != int(timer.FreeSessionCap.Seconds()) {
		t.Errorf("segments = %+v, want one of exactly 8 hours", segments)
	}

	status, endedAt := readSession(t, f.dbPath, "sess-1")
	if status != "completed" {
		t.Errorf("session status = %q, want completed", status)
	}
	if want := f.at(timer.FreeSessionCap); !endedAt.Equal(want) {
		t.Errorf("session ended at %v, want the cap %v", endedAt, want)
	}

	if _, err := os.Stat(f.statePath); !os.IsNotExist(err) {
		t.Errorf("state file still there (err = %v)", err)
	}
}

func TestPomodoroSession_NeverSendsTheFreeReminder(t *testing.T) {
	cfg := config.Default()
	tc := timer.ConfigFromPreset(cfg.Presets["classic"], cfg)
	f := newSessionFixture(t, tc, 10*time.Minute)

	f.tickAt(f.at(15*time.Minute), f.statePath)
	for _, m := range f.sent {
		if m == "You've been focusing for 10 minutes" {
			t.Errorf("a Pomodoro session sent the free reminder")
		}
	}
}

// readSession reads a session's final status and end time through a second
// connection, since storage has no reader for them.
func readSession(t *testing.T, dbPath, uid string) (string, time.Time) {
	t.Helper()
	conn, err := sql.Open("sqlite", dbPath)
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close()

	var status string
	var endedAt time.Time
	err = conn.QueryRow(`SELECT status, ended_at FROM sessions WHERE session_uid = ?`, uid).Scan(&status, &endedAt)
	if err != nil {
		t.Fatal(err)
	}
	return status, endedAt
}
