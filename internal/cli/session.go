package cli

import (
	"context"
	"fmt"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"

	"golang.org/x/term"

	"github.com/eskimetalci/pomelo-cli/internal/config"
	"github.com/eskimetalci/pomelo-cli/internal/notify"
	"github.com/eskimetalci/pomelo-cli/internal/paths"
	"github.com/eskimetalci/pomelo-cli/internal/reminders"
	"github.com/eskimetalci/pomelo-cli/internal/stats"
	"github.com/eskimetalci/pomelo-cli/internal/storage"
	"github.com/eskimetalci/pomelo-cli/internal/timer"
)

// runningSession owns the live Machine for a `pomelo start` invocation: the
// foreground countdown loop, raw-mode keypresses, and the control-socket
// server that lets other terminals pause/resume/stop/skip/switch it.
type runningSession struct {
	db      *storage.DB
	machine *timer.Machine
	cfg     config.Config

	taskID     *int64
	taskName   string
	reminderID string

	branchID   *int64
	repoName   string
	branchName string

	presetName string

	// segmentStartedAt is the start of the currently-open (unlogged)
	// segment. It tracks active work time only: it's reset on resume
	// (after a pause) and on task switch, so a paused interval or a
	// pre-switch interval is never double-counted or mis-attributed.
	segmentStartedAt time.Time

	// Free sessions only: remindAfter is when to send the one "you've been
	// focusing for…" notification (0 for none), and done is closed when
	// the session reaches its cap and ends itself.
	remindAfter time.Duration
	reminded    bool
	done        chan struct{}
}

func (s *runningSession) run() error {
	statePath, err := paths.StateFile()
	if err != nil {
		return err
	}
	socketPath, err := paths.SocketFile()
	if err != nil {
		return err
	}

	server, err := timer.Listen(socketPath)
	if err != nil {
		return fmt.Errorf("starting control socket: %w", err)
	}
	go server.Serve()
	defer server.Close()

	s.writeState(statePath)

	isTerminal := term.IsTerminal(int(os.Stdin.Fd()))
	var oldTermState *term.State
	if isTerminal {
		oldTermState, err = term.MakeRaw(int(os.Stdin.Fd()))
		if err != nil {
			isTerminal = false
		}
	}
	defer func() {
		if oldTermState != nil {
			term.Restore(int(os.Stdin.Fd()), oldTermState)
		}
	}()

	keyCh := make(chan byte)
	if isTerminal {
		go readKeys(keyCh)
	}

	sigCh := make(chan os.Signal, 1)
	signal.Notify(sigCh, syscall.SIGINT, syscall.SIGTERM, syscall.SIGHUP)
	defer signal.Stop(sigCh)

	fmt.Print(s.headerLine() + "\r\n")
	if isTerminal && s.machine.Config.IsFree() {
		fmt.Print("[space] pause/resume   [s] stats   [q] stop\r\n")
	} else if isTerminal {
		fmt.Print("[space] pause/resume   [n] skip   [s] stats   [q] stop\r\n")
	} else {
		fmt.Print("(no TTY detected — control this session with `pomelo pause|resume|skip|stop|switch` from another terminal)\r\n")
	}

	ticker := time.NewTicker(500 * time.Millisecond)
	defer ticker.Stop()

	// confirmingStop guards the 'q'/Ctrl-C keypress behind a y/N prompt so
	// an accidental keystroke doesn't end the session. It only applies to
	// that in-terminal keypress: `pomelo stop` from another terminal (or a
	// caught OS signal) is already a deliberate action and stops
	// immediately.
	confirmingStop := false

	for {
		select {
		case <-ticker.C:
			s.tick(statePath)
			if !confirmingStop {
				s.redraw()
			}

		case key := <-keyCh:
			if confirmingStop {
				confirmingStop = false
				if key == 'y' || key == 'Y' {
					s.doStop()
					fmt.Print("\r\nStopped.\r\n")
					return nil
				}
				fmt.Print("\r\n")
				s.redraw()
				continue
			}
			switch key {
			case ' ':
				s.togglePause()
				s.writeState(statePath)
			case 'n', 'N':
				if _, err := s.doSkip(); err == nil {
					s.writeState(statePath)
				}
			case 's', 'S':
				s.printQuickStats()
			case 'q', 'Q', 3: // 3 == Ctrl-C while in raw mode
				fmt.Print("\r\n\x1b[KStop session? [y/N] ")
				confirmingStop = true
				continue
			}
			s.redraw()

		case req := <-server.Requests:
			resp, shouldExit := s.handleCommand(req.Command)
			req.RespCh <- resp
			if shouldExit {
				fmt.Print("\r\nStopped (from another terminal).\r\n")
				return nil
			}
			s.writeState(statePath)
			if !confirmingStop {
				s.redraw()
			}

		case <-sigCh:
			s.doStop()
			fmt.Print("\r\nStopped.\r\n")
			return nil

		case <-s.done:
			fmt.Print("\r\nFree session reached 8 hours and was stopped.\r\n")
			return nil
		}
	}
}

func readKeys(ch chan<- byte) {
	buf := make([]byte, 1)
	for {
		n, err := os.Stdin.Read(buf)
		if err != nil {
			return
		}
		if n > 0 {
			ch <- buf[0]
		}
	}
}

func (s *runningSession) tick(statePath string) {
	s.tickAt(time.Now(), statePath)
}

// tickAt is tick with the clock passed in.
func (s *runningSession) tickAt(now time.Time, statePath string) {
	if res, ok := s.machine.CompletePhaseIfExpired(now); ok {
		s.onPhaseFinished(res)
		if res.SessionEnded {
			s.finishCapped(res.EndedAt)
			return
		}
		s.writeState(statePath)
	}
	s.maybeRemind(now)
}

func (s *runningSession) onPhaseFinished(res timer.PhaseResult) {
	_ = s.closeSegment(res.FinishedPhase, res.FinishedCycleNumber, s.segmentStartedAt, res.EndedAt)
	s.segmentStartedAt = res.EndedAt
	if res.SessionEnded {
		return
	}
	if res.FinishedPhase == timer.PhaseFocus {
		_ = s.db.RecordFocusCompletion(s.machine.SessionUID, res.EndedAt)
	}

	switch s.machine.Status {
	case timer.StatusRunning:
		s.notify(fmt.Sprintf("%s complete — starting %s", phaseLabel(res.FinishedPhase), phaseLabel(s.machine.Phase)))
	case timer.StatusCompleted:
		s.notify(fmt.Sprintf("%s complete — press n or run `pomelo skip` to continue", phaseLabel(res.FinishedPhase)))
	}
}

// closeSegment logs the just-finished span of active time. A stretch
// shorter than minLoggableSegment is dropped, as in the Pomelo app.
func (s *runningSession) closeSegment(phase timer.Phase, cycleNumber int, startedAt, endedAt time.Time) error {
	if endedAt.Sub(startedAt) < minLoggableSegment {
		return nil
	}
	dur := int(endedAt.Sub(startedAt).Seconds())
	return s.db.CreateSegment(storage.NewSegmentParams{
		SessionUID:      s.machine.SessionUID,
		TaskID:          s.taskID,
		BranchID:        s.branchID,
		Phase:           string(phase),
		CycleNumber:     cycleNumber,
		StartedAt:       startedAt,
		EndedAt:         endedAt,
		DurationSeconds: dur,
	})
}

func (s *runningSession) togglePause() {
	now := time.Now()
	switch s.machine.Status {
	case timer.StatusRunning:
		_ = s.closeSegment(s.machine.Phase, s.machine.CycleNumber, s.segmentStartedAt, now)
		_ = s.machine.Pause(now)
	case timer.StatusPaused:
		_ = s.machine.Resume(now)
		s.segmentStartedAt = now
	}
}

// doSkip force-advances to the next phase, whether that means cutting the
// current phase short or continuing past a natural completion that's
// waiting because auto-advance is off.
func (s *runningSession) doSkip() (string, error) {
	now := time.Now()

	if s.machine.Status == timer.StatusCompleted {
		if err := s.machine.Advance(now); err != nil {
			return "", err
		}
		s.segmentStartedAt = now
		return "advanced to " + phaseLabel(s.machine.Phase), nil
	}

	res, err := s.machine.Skip(now)
	if err != nil {
		return "", err
	}
	_ = s.closeSegment(res.FinishedPhase, res.FinishedCycleNumber, s.segmentStartedAt, res.EndedAt)
	s.segmentStartedAt = now

	if s.machine.Status == timer.StatusCompleted {
		_ = s.machine.Advance(now)
		s.segmentStartedAt = now
	}
	return "skipped to " + phaseLabel(s.machine.Phase), nil
}

func (s *runningSession) doSwitch(taskName string) (string, error) {
	now := time.Now()
	if s.machine.Status == timer.StatusRunning {
		_ = s.closeSegment(s.machine.Phase, s.machine.CycleNumber, s.segmentStartedAt, now)
		s.segmentStartedAt = now
	}

	id, err := s.db.GetOrCreateTask(taskName, "")
	if err != nil {
		return "", err
	}
	s.taskID = &id
	s.taskName = taskName
	s.reminderID = ""
	return "switched to task \"" + taskName + "\"", nil
}

func (s *runningSession) doStop() {
	now := time.Now()
	if s.machine.Status == timer.StatusRunning {
		_ = s.closeSegment(s.machine.Phase, s.machine.CycleNumber, s.segmentStartedAt, now)
	}
	s.machine.Stop()
	_ = s.db.EndSession(s.machine.SessionUID, now, "stopped")
	s.cleanUpAfterSession()
}

func (s *runningSession) handleCommand(cmd timer.Command) (resp timer.Response, shouldExit bool) {
	switch cmd.Cmd {
	case "pause":
		if s.machine.Status != timer.StatusRunning {
			return timer.Response{OK: false, Error: "not running"}, false
		}
		s.togglePause()
		return timer.Response{OK: true, Message: "paused"}, false

	case "resume":
		if s.machine.Status != timer.StatusPaused {
			return timer.Response{OK: false, Error: "not paused"}, false
		}
		s.togglePause()
		return timer.Response{OK: true, Message: "resumed"}, false

	case "stop":
		s.doStop()
		return timer.Response{OK: true, Message: "stopped"}, true

	case "skip":
		msg, err := s.doSkip()
		if err != nil {
			return timer.Response{OK: false, Error: err.Error()}, false
		}
		return timer.Response{OK: true, Message: msg}, false

	case "switch":
		task := strings.TrimSpace(cmd.Task)
		if task == "" {
			return timer.Response{OK: false, Error: "task name required"}, false
		}
		msg, err := s.doSwitch(task)
		if err != nil {
			return timer.Response{OK: false, Error: err.Error()}, false
		}
		return timer.Response{OK: true, Message: msg}, false

	default:
		return timer.Response{OK: false, Error: "unknown command: " + cmd.Cmd}, false
	}
}

func (s *runningSession) writeState(statePath string) {
	st := timer.State{
		PID:            os.Getpid(),
		SessionUID:     s.machine.SessionUID,
		PresetName:     s.presetName,
		Mode:           s.machine.Config.Mode,
		Phase:          s.machine.Phase,
		Status:         s.machine.Status,
		CycleNumber:    s.machine.CycleNumber,
		CycleLength:    s.machine.Config.CycleLength,
		TaskName:       s.taskName,
		RepoName:       s.repoName,
		BranchName:     s.branchName,
		PhaseStartedAt: s.machine.PhaseStartedAt,
	}
	switch s.machine.Status {
	case timer.StatusRunning:
		st.PhaseEndsAt = s.machine.PhaseEndsAt
	case timer.StatusPaused:
		st.RemainingSeconds = int(s.machine.RemainingAtPause.Seconds())
	}
	_ = timer.WriteState(statePath, st)
}

// printQuickStats prints a one-line "today" summary without disturbing the
// running timer, for the `s` in-session keypress shortcut.
func (s *runningSession) printQuickStats() {
	since, _ := rangeSince("today") // "today" is always a valid range
	records, err := s.db.FocusSegmentsSince(since)
	if err != nil {
		fmt.Printf("\r\n(stats unavailable: %v)\r\n", err)
		return
	}
	summary := stats.Aggregate(records)

	fmt.Printf("\r\ntoday: %s focus across %d session(s)",
		stats.FormatSeconds(summary.Totals.TotalSeconds), summary.Totals.SessionCount)
	if len(summary.ByBranch) > 0 {
		top := summary.ByBranch[0]
		fmt.Printf("  ·  top branch: %s (%s)", top.Label, stats.FormatSeconds(top.Seconds))
	}
	if len(summary.ByTask) > 0 {
		top := summary.ByTask[0]
		fmt.Printf("  ·  top task: %s (%s)", top.Label, stats.FormatSeconds(top.Seconds))
	}
	fmt.Print("\r\n")
}

func (s *runningSession) redraw() {
	if s.machine.Config.IsFree() {
		s.redrawFree()
		return
	}
	remaining := s.machine.Remaining(time.Now())
	fmt.Printf("\r\x1b[K%s  %s  cycle %d/%d%s",
		phaseLabel(s.machine.Phase), formatDuration(remaining),
		s.machine.CycleNumber, s.machine.Config.CycleLength, statusSuffix(s.machine.Status))
}

func (s *runningSession) headerLine() string {
	parts := []string{fmt.Sprintf("Starting %q session", s.presetName)}
	if s.machine.Config.IsFree() {
		parts = []string{"Starting a free session (counts up until you stop it, 8h at most)"}
	} else if s.machine.CycleNumber > 1 {
		parts = append(parts, fmt.Sprintf("continuing today at cycle %d/%d", s.machine.CycleNumber, s.machine.Config.CycleLength))
	}
	if s.branchName != "" {
		parts = append(parts, fmt.Sprintf("branch %s (%s)", s.branchName, s.repoName))
	}
	if s.taskName != "" {
		parts = append(parts, fmt.Sprintf("task %q", s.taskName))
	}
	return strings.Join(parts, " — ")
}

func phaseLabel(p timer.Phase) string {
	switch p {
	case timer.PhaseFocus:
		return "Focus"
	case timer.PhaseShortBreak:
		return "Short Break"
	case timer.PhaseLongBreak:
		return "Long Break"
	default:
		return string(p)
	}
}

func statusSuffix(st timer.Status) string {
	switch st {
	case timer.StatusPaused:
		return "  [PAUSED]"
	case timer.StatusCompleted:
		return "  [complete — press n or run `pomelo skip`]"
	default:
		return ""
	}
}

// sendNotification is the notification sender; tests replace it.
var sendNotification = notify.Notify

// notify sends a macOS notification unless they are turned off in config.
func (s *runningSession) notify(message string) {
	if !s.cfg.Notifications.Enabled {
		return
	}
	sendNotification("pomelo", message)
}

// cleanUpAfterSession does what every ending needs: complete the tied
// reminder, if that is on, and remove the state file.
func (s *runningSession) cleanUpAfterSession() {
	if s.taskID != nil && s.reminderID != "" && s.cfg.Reminders.Enabled && s.cfg.Reminders.CompleteOnSessionEnd {
		ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		_ = reminders.Complete(ctx, s.reminderID)
		cancel()
	}

	if statePath, err := paths.StateFile(); err == nil {
		_ = timer.ClearState(statePath)
	}
}
