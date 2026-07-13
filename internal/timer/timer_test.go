package timer

import (
	"testing"
	"time"
)

func baseTime() time.Time {
	return time.Date(2026, 1, 1, 9, 0, 0, 0, time.UTC)
}

func TestNewMachine_StartsAtFocusCycle1(t *testing.T) {
	now := baseTime()
	cfg := Config{FocusMinutes: 25, ShortBreakMinutes: 5, LongBreakMinutes: 15, CycleLength: 2, AutoAdvance: true}
	m := NewMachine(cfg, "sess-1", now)

	if m.Phase != PhaseFocus || m.CycleNumber != 1 || m.Status != StatusRunning {
		t.Fatalf("got phase=%v cycle=%d status=%v", m.Phase, m.CycleNumber, m.Status)
	}
	if got, want := m.Remaining(now), 25*time.Minute; got != want {
		t.Errorf("Remaining = %v, want %v", got, want)
	}
}

func TestFullCycle_AutoAdvance(t *testing.T) {
	now := baseTime()
	cfg := Config{FocusMinutes: 25, ShortBreakMinutes: 5, LongBreakMinutes: 15, CycleLength: 2, AutoAdvance: true}
	m := NewMachine(cfg, "sess-1", now)

	// Focus 1 -> shortBreak
	now = now.Add(25 * time.Minute)
	res, ok := m.CompletePhaseIfExpired(now)
	if !ok {
		t.Fatal("expected phase to be expired")
	}
	if res.FinishedPhase != PhaseFocus || res.FinishedCycleNumber != 1 || res.IsCycleComplete {
		t.Errorf("unexpected result after focus 1: %+v", res)
	}
	if m.Phase != PhaseShortBreak || m.Status != StatusRunning {
		t.Fatalf("expected running shortBreak, got phase=%v status=%v", m.Phase, m.Status)
	}

	// shortBreak -> Focus 2 (cycle number increments)
	now = now.Add(5 * time.Minute)
	res, ok = m.CompletePhaseIfExpired(now)
	if !ok || res.FinishedPhase != PhaseShortBreak {
		t.Fatalf("expected shortBreak to finish, got %+v ok=%v", res, ok)
	}
	if m.Phase != PhaseFocus || m.CycleNumber != 2 {
		t.Fatalf("expected focus cycle 2, got phase=%v cycle=%d", m.Phase, m.CycleNumber)
	}

	// Focus 2 (last in cycle, CycleLength=2) -> longBreak, cycle complete
	now = now.Add(25 * time.Minute)
	res, ok = m.CompletePhaseIfExpired(now)
	if !ok {
		t.Fatal("expected focus 2 to be expired")
	}
	if res.FinishedPhase != PhaseFocus || res.FinishedCycleNumber != 2 || !res.IsCycleComplete {
		t.Errorf("expected cycle-complete focus finish, got %+v", res)
	}
	if m.Phase != PhaseLongBreak {
		t.Fatalf("expected longBreak, got %v", m.Phase)
	}

	// longBreak -> back to Focus, cycle resets to 1
	now = now.Add(15 * time.Minute)
	res, ok = m.CompletePhaseIfExpired(now)
	if !ok || res.FinishedPhase != PhaseLongBreak {
		t.Fatalf("expected longBreak to finish, got %+v ok=%v", res, ok)
	}
	if m.Phase != PhaseFocus || m.CycleNumber != 1 {
		t.Fatalf("expected cycle reset to focus/1, got phase=%v cycle=%d", m.Phase, m.CycleNumber)
	}
}

func TestCompletePhaseIfExpired_NotYetDue(t *testing.T) {
	now := baseTime()
	cfg := Config{FocusMinutes: 25, ShortBreakMinutes: 5, LongBreakMinutes: 15, CycleLength: 4, AutoAdvance: true}
	m := NewMachine(cfg, "sess-1", now)

	_, ok := m.CompletePhaseIfExpired(now.Add(10 * time.Minute))
	if ok {
		t.Fatal("phase should not be expired yet")
	}
}

func TestAutoAdvanceOff_WaitsForAdvance(t *testing.T) {
	now := baseTime()
	cfg := Config{FocusMinutes: 25, ShortBreakMinutes: 5, LongBreakMinutes: 15, CycleLength: 4, AutoAdvance: false}
	m := NewMachine(cfg, "sess-1", now)

	now = now.Add(25 * time.Minute)
	res, ok := m.CompletePhaseIfExpired(now)
	if !ok || res.FinishedPhase != PhaseFocus {
		t.Fatalf("expected focus to finish, got %+v ok=%v", res, ok)
	}
	if m.Status != StatusCompleted {
		t.Fatalf("expected StatusCompleted while waiting for Advance, got %v", m.Status)
	}
	// The phase shouldn't silently continue ticking while completed.
	if _, ok := m.CompletePhaseIfExpired(now.Add(time.Minute)); ok {
		t.Fatal("did not expect further expiry while status is completed")
	}

	if err := m.Advance(now); err != nil {
		t.Fatalf("Advance: %v", err)
	}
	if m.Phase != PhaseShortBreak || m.Status != StatusRunning {
		t.Fatalf("expected running shortBreak after Advance, got phase=%v status=%v", m.Phase, m.Status)
	}

	if err := m.Advance(now); err != ErrNotCompleted {
		t.Fatalf("expected ErrNotCompleted calling Advance twice, got %v", err)
	}
}

func TestPauseResume(t *testing.T) {
	now := baseTime()
	cfg := Config{FocusMinutes: 25, ShortBreakMinutes: 5, LongBreakMinutes: 15, CycleLength: 4, AutoAdvance: true}
	m := NewMachine(cfg, "sess-1", now)

	now = now.Add(10 * time.Minute)
	if err := m.Pause(now); err != nil {
		t.Fatalf("Pause: %v", err)
	}
	if got, want := m.Remaining(now), 15*time.Minute; got != want {
		t.Errorf("Remaining after pause = %v, want %v", got, want)
	}

	// Time passes while paused; remaining must not change.
	later := now.Add(2 * time.Hour)
	if got, want := m.Remaining(later), 15*time.Minute; got != want {
		t.Errorf("Remaining while paused = %v, want %v", got, want)
	}

	if err := m.Resume(later); err != nil {
		t.Fatalf("Resume: %v", err)
	}
	if got, want := m.Remaining(later), 15*time.Minute; got != want {
		t.Errorf("Remaining right after resume = %v, want %v", got, want)
	}
	if got, want := m.Remaining(later.Add(15*time.Minute)), time.Duration(0); got != want {
		t.Errorf("Remaining at resumed deadline = %v, want %v", got, want)
	}

	if err := m.Resume(later); err != ErrNotPaused {
		t.Fatalf("expected ErrNotPaused resuming an already-running machine, got %v", err)
	}
}

func TestSkip_ForcesCompletionEarly(t *testing.T) {
	now := baseTime()
	cfg := Config{FocusMinutes: 25, ShortBreakMinutes: 5, LongBreakMinutes: 15, CycleLength: 4, AutoAdvance: true}
	m := NewMachine(cfg, "sess-1", now)

	skipAt := now.Add(2 * time.Minute)
	res, err := m.Skip(skipAt)
	if err != nil {
		t.Fatalf("Skip: %v", err)
	}
	if res.EndedAt != skipAt || res.FinishedPhase != PhaseFocus {
		t.Errorf("unexpected skip result: %+v", res)
	}
	if m.Phase != PhaseShortBreak {
		t.Fatalf("expected shortBreak after skip, got %v", m.Phase)
	}
}

func TestStop(t *testing.T) {
	now := baseTime()
	cfg := Config{FocusMinutes: 25, ShortBreakMinutes: 5, LongBreakMinutes: 15, CycleLength: 4, AutoAdvance: true}
	m := NewMachine(cfg, "sess-1", now)
	m.Stop()
	if m.Status != StatusStopped {
		t.Fatalf("expected StatusStopped, got %v", m.Status)
	}
}
