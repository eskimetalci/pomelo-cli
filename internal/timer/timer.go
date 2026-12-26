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

// Mode is how the timer runs. The zero value is ModePomodoro.
type Mode string

const (
	// ModePomodoro counts down through focus and break phases, in cycles.
	ModePomodoro Mode = "pomodoro"
	// ModeFree is one session that counts up from zero with no breaks,
	// until it is stopped or reaches FreeSessionCap.
	ModeFree Mode = "free"
)

// FreeSessionCap is when a free session stops itself, so a forgotten
// timer can't run on. It matches the Pomelo app.
const FreeSessionCap = 8 * time.Hour

// Config is a fully-resolved timer configuration (a preset plus any
// per-run overrides already applied).
type Config struct {
	Mode              Mode
	FocusMinutes      int
	ShortBreakMinutes int
	LongBreakMinutes  int
	CycleLength       int // number of focus phases per big cycle before a long break

	// LongBreakEnabled false means every break is a short one.
	LongBreakEnabled bool
	// AutoStartBreak starts the break as soon as a focus phase ends;
	// AutoStartFocus starts the next focus phase as soon as a break ends.
	// When off, the machine waits in StatusCompleted for Advance.
	AutoStartBreak bool
	AutoStartFocus bool
}

// IsFree reports whether this is a free (count-up) session.
func (c Config) IsFree() bool { return c.Mode == ModeFree }

// PhaseDuration returns how long phase p lasts under this config. A free
// session is a single focus phase that lasts until the cap.
func (c Config) PhaseDuration(p Phase) time.Duration {
	if c.IsFree() && p == PhaseFocus {
		return FreeSessionCap
	}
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
	ErrFreeNoPhases = errors.New("timer: a free session has no phases to skip")
)

// PhaseResult describes a phase that just finished, for the caller to log
// as a segment.
type PhaseResult struct {
	FinishedPhase       Phase
	FinishedCycleNumber int
	StartedAt           time.Time
	EndedAt             time.Time
	IsCycleComplete     bool // true when the finished phase was the last focus phase before a long break
	SessionEnded        bool // true when a free session reached FreeSessionCap and stopped itself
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

// NewMachine starts a fresh run at the first focus phase of a cycle.
func NewMachine(cfg Config, sessionUID string, now time.Time) *Machine {
	return NewMachineAtCycle(cfg, sessionUID, now, 1)
}

// NewMachineAtCycle starts a fresh run at a focus phase part-way through a
// cycle, so the position can carry over from earlier sessions. A
// cycleNumber outside 1..CycleLength starts at 1.
func NewMachineAtCycle(cfg Config, sessionUID string, now time.Time, cycleNumber int) *Machine {
	if cycleNumber < 1 || cycleNumber > cfg.CycleLength {
		cycleNumber = 1
	}
	m := &Machine{
		Config:         cfg,
		SessionUID:     sessionUID,
		Phase:          PhaseFocus,
		CycleNumber:    cycleNumber,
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

// Elapsed returns how long a free session has been counting, not
// including paused time. It is zero for a Pomodoro run.
func (m *Machine) Elapsed(now time.Time) time.Duration {
	if !m.Config.IsFree() {
		return 0
	}
	switch m.Status {
	case StatusRunning, StatusPaused:
		return FreeSessionCap - m.Remaining(now)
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
// its time is up, and applies the same auto-start/pending-completion
// logic as a natural expiry. A free session has nothing to skip to.
func (m *Machine) Skip(now time.Time) (PhaseResult, error) {
	if m.Config.IsFree() {
		return PhaseResult{}, ErrFreeNoPhases
	}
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

	if m.Config.IsFree() {
		// The cap was reached: the session is over, with no break to offer.
		m.Status = StatusStopped
		result.SessionEnded = true
		return result
	}

	next, nextCycleNumber, cycleComplete := m.nextPhase()
	result.IsCycleComplete = cycleComplete

	autoStart := m.Config.AutoStartBreak
	if next == PhaseFocus {
		autoStart = m.Config.AutoStartFocus
	}

	if autoStart {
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
// focus/shortBreak. With long breaks off, the last focus phase of a cycle
// is followed by a short break and the count starts again.
func (m *Machine) nextPhase() (next Phase, nextCycleNumber int, cycleComplete bool) {
	switch m.Phase {
	case PhaseFocus:
		if m.CycleNumber >= m.Config.CycleLength && m.Config.LongBreakEnabled {
			return PhaseLongBreak, m.CycleNumber, true
		}
		return PhaseShortBreak, m.CycleNumber, false
	case PhaseShortBreak:
		if m.CycleNumber >= m.Config.CycleLength {
			return PhaseFocus, 1, false
		}
		return PhaseFocus, m.CycleNumber + 1, false
	case PhaseLongBreak:
		return PhaseFocus, 1, false
	default:
		return PhaseFocus, 1, false
	}
}
