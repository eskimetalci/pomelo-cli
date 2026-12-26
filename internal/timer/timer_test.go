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
	cfg := Config{FocusMinutes: 25, ShortBreakMinutes: 5, LongBreakMinutes: 15, CycleLength: 2, LongBreakEnabled: true, AutoStartBreak: true, AutoStartFocus: true}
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
	cfg := Config{FocusMinutes: 25, ShortBreakMinutes: 5, LongBreakMinutes: 15, CycleLength: 2, LongBreakEnabled: true, AutoStartBreak: true, AutoStartFocus: true}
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
	cfg := Config{FocusMinutes: 25, ShortBreakMinutes: 5, LongBreakMinutes: 15, CycleLength: 4, LongBreakEnabled: true, AutoStartBreak: true, AutoStartFocus: true}
	m := NewMachine(cfg, "sess-1", now)

	_, ok := m.CompletePhaseIfExpired(now.Add(10 * time.Minute))
	if ok {
		t.Fatal("phase should not be expired yet")
	}
}

func TestAutoAdvanceOff_WaitsForAdvance(t *testing.T) {
	now := baseTime()
	cfg := Config{FocusMinutes: 25, ShortBreakMinutes: 5, LongBreakMinutes: 15, CycleLength: 4, LongBreakEnabled: true}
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
	cfg := Config{FocusMinutes: 25, ShortBreakMinutes: 5, LongBreakMinutes: 15, CycleLength: 4, LongBreakEnabled: true, AutoStartBreak: true, AutoStartFocus: true}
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
	cfg := Config{FocusMinutes: 25, ShortBreakMinutes: 5, LongBreakMinutes: 15, CycleLength: 4, LongBreakEnabled: true, AutoStartBreak: true, AutoStartFocus: true}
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
	cfg := Config{FocusMinutes: 25, ShortBreakMinutes: 5, LongBreakMinutes: 15, CycleLength: 4, LongBreakEnabled: true, AutoStartBreak: true, AutoStartFocus: true}
	m := NewMachine(cfg, "sess-1", now)
	m.Stop()
	if m.Status != StatusStopped {
		t.Fatalf("expected StatusStopped, got %v", m.Status)
	}
}

func pomodoro(cycle int) Config {
	return Config{FocusMinutes: 25, ShortBreakMinutes: 5, LongBreakMinutes: 15, CycleLength: cycle,
		LongBreakEnabled: true, AutoStartBreak: true, AutoStartFocus: true}
}

func TestFree_CountsUpAndPausedTimeDoesNotCount(t *testing.T) {
	now := baseTime()
	m := NewMachine(FreeConfig(), "sess-1", now)

	if got := m.Elapsed(now); got != 0 {
		t.Fatalf("Elapsed at start = %v, want 0", got)
	}
	now = now.Add(40 * time.Minute)
	if got, want := m.Elapsed(now), 40*time.Minute; got != want {
		t.Errorf("Elapsed = %v, want %v", got, want)
	}

	if err := m.Pause(now); err != nil {
		t.Fatal(err)
	}
	now = now.Add(2 * time.Hour) // away from the desk
	if got, want := m.Elapsed(now), 40*time.Minute; got != want {
		t.Errorf("Elapsed while paused = %v, want %v", got, want)
	}
	if err := m.Resume(now); err != nil {
		t.Fatal(err)
	}
	now = now.Add(5 * time.Minute)
	if got, want := m.Elapsed(now), 45*time.Minute; got != want {
		t.Errorf("Elapsed after resume = %v, want %v", got, want)
	}
}

func TestFree_StopsItselfAtTheCap(t *testing.T) {
	start := baseTime()
	m := NewMachine(FreeConfig(), "sess-1", start)

	if _, ok := m.CompletePhaseIfExpired(start.Add(FreeSessionCap - time.Second)); ok {
		t.Fatal("ended before the cap")
	}
	res, ok := m.CompletePhaseIfExpired(start.Add(FreeSessionCap + time.Minute))
	if !ok {
		t.Fatal("expected the session to end at the cap")
	}
	if !res.SessionEnded || res.FinishedPhase != PhaseFocus {
		t.Errorf("unexpected result: %+v", res)
	}
	if want := start.Add(FreeSessionCap); !res.EndedAt.Equal(want) {
		t.Errorf("EndedAt = %v, want the cap %v", res.EndedAt, want)
	}
	if m.Status != StatusStopped {
		t.Errorf("Status = %v, want stopped", m.Status)
	}
}

func TestFree_HasNothingToSkip(t *testing.T) {
	m := NewMachine(FreeConfig(), "sess-1", baseTime())
	if _, err := m.Skip(baseTime().Add(time.Minute)); err != ErrFreeNoPhases {
		t.Errorf("Skip error = %v, want ErrFreeNoPhases", err)
	}
	if m.Status != StatusRunning {
		t.Errorf("Status = %v, want still running", m.Status)
	}
}

func TestLongBreakOff_EveryBreakIsShortAndTheCountWraps(t *testing.T) {
	now := baseTime()
	cfg := pomodoro(2)
	cfg.LongBreakEnabled = false
	m := NewMachine(cfg, "sess-1", now)

	want := []struct {
		phase Phase
		cycle int
	}{
		{PhaseShortBreak, 1}, {PhaseFocus, 2}, {PhaseShortBreak, 2}, {PhaseFocus, 1}, {PhaseShortBreak, 1},
	}
	for i, w := range want {
		res, err := m.Skip(now)
		if err != nil {
			t.Fatal(err)
		}
		if res.IsCycleComplete {
			t.Errorf("step %d: cycle reported complete with long breaks off", i)
		}
		if m.Phase != w.phase || m.CycleNumber != w.cycle {
			t.Errorf("step %d: got %v cycle %d, want %v cycle %d", i, m.Phase, m.CycleNumber, w.phase, w.cycle)
		}
	}
}

func TestAutoStart_BreakAndFocusAreSeparate(t *testing.T) {
	now := baseTime()
	cfg := pomodoro(4)
	cfg.AutoStartFocus = false // breaks start by themselves, focus waits
	m := NewMachine(cfg, "sess-1", now)

	now = now.Add(25 * time.Minute)
	if _, ok := m.CompletePhaseIfExpired(now); !ok {
		t.Fatal("focus should have ended")
	}
	if m.Phase != PhaseShortBreak || m.Status != StatusRunning {
		t.Fatalf("after focus: got %v %v, want a running short break", m.Phase, m.Status)
	}

	now = now.Add(5 * time.Minute)
	if _, ok := m.CompletePhaseIfExpired(now); !ok {
		t.Fatal("break should have ended")
	}
	if m.Status != StatusCompleted {
		t.Fatalf("after break: status %v, want completed (waiting)", m.Status)
	}
	if err := m.Advance(now); err != nil {
		t.Fatal(err)
	}
	if m.Phase != PhaseFocus || m.CycleNumber != 2 {
		t.Errorf("after Advance: got %v cycle %d, want focus cycle 2", m.Phase, m.CycleNumber)
	}
}

func TestNewMachineAtCycle_PicksUpPartWayAndReachesTheLongBreak(t *testing.T) {
	now := baseTime()
	m := NewMachineAtCycle(pomodoro(4), "sess-1", now, 4)
	if m.CycleNumber != 4 {
		t.Fatalf("CycleNumber = %d, want 4", m.CycleNumber)
	}
	res, ok := m.CompletePhaseIfExpired(now.Add(25 * time.Minute))
	if !ok || !res.IsCycleComplete || m.Phase != PhaseLongBreak {
		t.Errorf("got ok=%v result=%+v phase=%v, want a long break", ok, res, m.Phase)
	}

	for _, bad := range []int{0, -1, 5} {
		if got := NewMachineAtCycle(pomodoro(4), "sess-1", now, bad).CycleNumber; got != 1 {
			t.Errorf("cycle %d: started at %d, want 1", bad, got)
		}
	}
}
