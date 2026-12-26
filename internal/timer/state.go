package timer

import (
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"syscall"
	"time"
)

// ErrNoState is returned by ReadState when no session is (or was) running.
var ErrNoState = errors.New("timer: no session state found")

// State is the on-disk snapshot written to run/state.json on every
// transition, so `pomelo status` (or `pause`/`resume`/etc. from another
// terminal) can inspect or control the running session without needing to
// share memory with the owning process.
type State struct {
	PID         int    `json:"pid"`
	SessionUID  string `json:"session_uid"`
	PresetName  string `json:"preset_name"`
	Mode        Mode   `json:"mode,omitempty"`
	Phase       Phase  `json:"phase"`
	Status      Status `json:"status"`
	CycleNumber int    `json:"cycle_number"`
	CycleLength int    `json:"cycle_length"`
	TaskName    string `json:"task_name,omitempty"`
	RepoName    string `json:"repo_name,omitempty"`
	BranchName  string `json:"branch_name,omitempty"`

	PhaseStartedAt   time.Time `json:"phase_started_at"`
	PhaseEndsAt      time.Time `json:"phase_ends_at,omitempty"`     // valid when Status == running
	RemainingSeconds int       `json:"remaining_seconds,omitempty"` // valid when Status == paused

	UpdatedAt time.Time `json:"updated_at"`
}

// Remaining computes time left in the current phase from the state
// snapshot's stored timestamps, without needing the live Machine.
func (s State) Remaining(now time.Time) time.Duration {
	switch s.Status {
	case StatusPaused:
		return time.Duration(s.RemainingSeconds) * time.Second
	case StatusRunning:
		d := s.PhaseEndsAt.Sub(now)
		if d < 0 {
			d = 0
		}
		return d
	default:
		return 0
	}
}

// Elapsed computes how long a free session has been counting, from the
// snapshot alone. It is zero for a Pomodoro run.
func (s State) Elapsed(now time.Time) time.Duration {
	if s.Mode != ModeFree {
		return 0
	}
	return FreeSessionCap - s.Remaining(now)
}

// WriteState atomically writes s to path (write-to-temp then rename, so
// concurrent readers never observe a partial write).
func WriteState(path string, s State) error {
	s.UpdatedAt = time.Now()
	data, err := json.MarshalIndent(s, "", "  ")
	if err != nil {
		return err
	}

	dir := filepath.Dir(path)
	tmp, err := os.CreateTemp(dir, ".state-*.json.tmp")
	if err != nil {
		return err
	}
	tmpPath := tmp.Name()
	defer os.Remove(tmpPath) // no-op once renamed

	if _, err := tmp.Write(data); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	return os.Rename(tmpPath, path)
}

// ReadState reads the state file at path. It returns ErrNoState if no
// session is (or was) recorded there.
func ReadState(path string) (State, error) {
	data, err := os.ReadFile(path)
	if os.IsNotExist(err) {
		return State{}, ErrNoState
	}
	if err != nil {
		return State{}, err
	}
	var s State
	if err := json.Unmarshal(data, &s); err != nil {
		return State{}, err
	}
	return s, nil
}

// ClearState removes the state file. Missing file is not an error.
func ClearState(path string) error {
	err := os.Remove(path)
	if err != nil && !os.IsNotExist(err) {
		return err
	}
	return nil
}

// ProcessAlive reports whether pid refers to a live process, used to
// detect a state file left behind by a crashed/killed owning process.
func ProcessAlive(pid int) bool {
	if pid <= 0 {
		return false
	}
	// Signal 0 performs no-op error checking: ESRCH means "no such
	// process," any other outcome (nil or EPERM) means it's alive.
	err := syscall.Kill(pid, syscall.Signal(0))
	return err == nil || errors.Is(err, syscall.EPERM)
}
