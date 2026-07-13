// Package timer implements pomelo's Pomodoro phase state machine: pure,
// in-memory, and driven entirely by explicit timestamps so it's testable
// without sleeping and reusable by both the foreground CLI loop and tests.
package timer

import (
	"errors"
	"time"
)

// Phase is one stage of a Pomodoro cycle.
type Phase string

const (
	PhaseFocus      Phase = "focus"
	PhaseShortBreak Phase = "shortBreak"
	PhaseLongBreak  Phase = "longBreak"
)

// Status is the machine's current run state.
type Status string

const (
	StatusRunning   Status = "running"
	StatusPaused    Status = "paused"
	StatusCompleted Status = "completed" // phase finished; waiting for Advance (auto-advance off)
	StatusStopped   Status = "stopped"
)

// Config is a fully-resolved timer configuration (a preset plus any
// per-run overrides already applied).
type Config struct {
	FocusMinutes      int
	ShortBreakMinutes int
	LongBreakMinutes  int
	CycleLength       int // number of focus phases per big cycle before a long break
	AutoAdvance       bool
}

// PhaseDuration returns how long phase p lasts under this config.
func (c Config) PhaseDuration(p Phase) time.Duration {
	switch p {
	case PhaseFocus:
		return time.Duration(c.FocusMinutes) * time.Minute
	case PhaseShortBreak:
		return time.Duration(c.ShortBreakMinutes) * time.Minute
	case PhaseLongBreak:
		return time.Duration(c.LongBreakMinutes) * time.Minute
	default:
		return 0
	}
}

var (
	ErrNotRunning   = errors.New("timer: not running")
	ErrNotPaused    = errors.New("timer: not paused")
	ErrNotCompleted = errors.New("timer: no pending phase to advance to")
)

// PhaseResult describes a phase that just finished, for the caller to log
// as a segment.
type PhaseResult struct {
	FinishedPhase       Phase
	FinishedCycleNumber int
	StartedAt           time.Time
	EndedAt             time.Time
	IsCycleComplete     bool // true when the finished phase was the last focus phase before a long break
}

// Machine is a single Pomodoro run: a sequence of focus/break phases.
type Machine struct {
	Config      Config
	SessionUID  string
	Phase       Phase
	CycleNumber int // 1-based count of focus phases completed within the current big cycle
	Status      Status

	PhaseStartedAt   time.Time
	PhaseEndsAt      time.Time     // valid when Status == running
	RemainingAtPause time.Duration // valid when Status == paused

	pendingPhase       Phase // valid when Status == completed
	pendingCycleNumber int
}

// NewMachine starts a fresh run at the first focus phase.
func NewMachine(cfg Config, sessionUID string, now time.Time) *Machine {
	m := &Machine{
		Config:         cfg,
		SessionUID:     sessionUID,
		Phase:          PhaseFocus,
		CycleNumber:    1,
		Status:         StatusRunning,
		PhaseStartedAt: now,
	}
	m.PhaseEndsAt = now.Add(cfg.PhaseDuration(PhaseFocus))
	return m
}

// Remaining returns how much time is left in the current phase.
func (m *Machine) Remaining(now time.Time) time.Duration {
	switch m.Status {
	case StatusPaused:
		return m.RemainingAtPause
	case StatusRunning:
		d := m.PhaseEndsAt.Sub(now)
		if d < 0 {
			d = 0
		}
		return d
	default:
		return 0
	}
}

// IsExpired reports whether the running phase's duration has elapsed.
func (m *Machine) IsExpired(now time.Time) bool {
	return m.Status == StatusRunning && !m.PhaseEndsAt.After(now)
}

// Pause freezes the remaining time in the current phase.
func (m *Machine) Pause(now time.Time) error {
	if m.Status != StatusRunning {
		return ErrNotRunning
	}
	m.RemainingAtPause = m.Remaining(now)
	m.Status = StatusPaused
	return nil
}

// Resume restarts the phase from its frozen remaining time.
func (m *Machine) Resume(now time.Time) error {
	if m.Status != StatusPaused {
		return ErrNotPaused
	}
	m.PhaseStartedAt = now
	m.PhaseEndsAt = now.Add(m.RemainingAtPause)
	m.Status = StatusRunning
	return nil
}

// Stop terminates the run. The caller is responsible for logging the
// in-flight segment before calling this.
func (m *Machine) Stop() {
	m.Status = StatusStopped
}

// CompletePhaseIfExpired finalizes the current phase if its time is up,
// returning the result and true. If auto-advance is on, the machine
// immediately starts the next phase; otherwise it moves to StatusCompleted
// and waits for Advance.
func (m *Machine) CompletePhaseIfExpired(now time.Time) (PhaseResult, bool) {
	if !m.IsExpired(now) {
		return PhaseResult{}, false
	}
	return m.completePhase(m.PhaseEndsAt), true
}

// Skip force-finishes the current phase right now, regardless of whether
// its time is up, and applies the same auto-advance/pending-completion
// logic as a natural expiry.
func (m *Machine) Skip(now time.Time) (PhaseResult, error) {
	if m.Status != StatusRunning && m.Status != StatusPaused {
		return PhaseResult{}, ErrNotRunning
	}
	return m.completePhase(now), nil
}

func (m *Machine) completePhase(endedAt time.Time) PhaseResult {
	result := PhaseResult{
		FinishedPhase:       m.Phase,
		FinishedCycleNumber: m.CycleNumber,
		StartedAt:           m.PhaseStartedAt,
		EndedAt:             endedAt,
	}

	next, nextCycleNumber, cycleComplete := m.nextPhase()
	result.IsCycleComplete = cycleComplete

	if m.Config.AutoAdvance {
		m.Phase = next
		m.CycleNumber = nextCycleNumber
		m.Status = StatusRunning
		m.PhaseStartedAt = endedAt
		m.PhaseEndsAt = endedAt.Add(m.Config.PhaseDuration(next))
	} else {
		m.pendingPhase = next
		m.pendingCycleNumber = nextCycleNumber
		m.Status = StatusCompleted
	}
	return result
}

// Advance applies a pending phase transition after the machine reached
// StatusCompleted with auto-advance off (used by `pomelo skip`/keypress
// when waiting for the user).
func (m *Machine) Advance(now time.Time) error {
	if m.Status != StatusCompleted {
		return ErrNotCompleted
	}
	m.Phase = m.pendingPhase
	m.CycleNumber = m.pendingCycleNumber
	m.Status = StatusRunning
	m.PhaseStartedAt = now
	m.PhaseEndsAt = now.Add(m.Config.PhaseDuration(m.Phase))
	return nil
}

// nextPhase computes the phase and cycle number that follow the current
// one, per the Pomodoro cycle rules: after CycleLength focus phases, take
// a long break and reset the cycle count; otherwise alternate
// focus/shortBreak.
func (m *Machine) nextPhase() (next Phase, nextCycleNumber int, cycleComplete bool) {
	switch m.Phase {
	case PhaseFocus:
		if m.CycleNumber >= m.Config.CycleLength {
			return PhaseLongBreak, m.CycleNumber, true
		}
		return PhaseShortBreak, m.CycleNumber, false
	case PhaseShortBreak:
		return PhaseFocus, m.CycleNumber + 1, false
	case PhaseLongBreak:
		return PhaseFocus, 1, false
	default:
		return PhaseFocus, 1, false
	}
}
