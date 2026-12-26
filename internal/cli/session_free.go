package cli

import (
	"context"
	"fmt"
	"time"

	"github.com/eskimetalci/pomelo-cli/internal/notify"
	"github.com/eskimetalci/pomelo-cli/internal/paths"
	"github.com/eskimetalci/pomelo-cli/internal/reminders"
	"github.com/eskimetalci/pomelo-cli/internal/timer"
)

// minLoggableSegment is the shortest stretch of time worth a log entry.
// It matches kMinLoggableSegment in the Pomelo app.
const minLoggableSegment = time.Minute

// notify sends a macOS notification unless they are turned off in config.
func (s *runningSession) notify(message string) {
	if !s.cfg.Notifications.Enabled {
		return
	}
	notify.Notify("pomelo", message)
}

// maybeRemind sends a free session's one "you've been focusing for…"
// notification once its focus time passes remindAfter. Paused time
// doesn't count, and the timer keeps running.
func (s *runningSession) maybeRemind(now time.Time) {
	if s.reminded || s.remindAfter <= 0 || !s.machine.Config.IsFree() {
		return
	}
	if s.machine.Status != timer.StatusRunning || s.machine.Elapsed(now) < s.remindAfter {
		return
	}
	s.reminded = true
	s.notify("You've been focusing for " + formatMinutes(s.remindAfter))
}

// finishCapped ends a free session that reached timer.FreeSessionCap. Its
// time is already logged by then; this closes the session and tells run's
// loop to exit.
func (s *runningSession) finishCapped(endedAt time.Time) {
	_ = s.db.EndSession(s.machine.SessionUID, endedAt, "completed")
	s.cleanUpAfterSession()
	s.notify("Free session reached 8 hours and was stopped")
	if s.done != nil {
		close(s.done)
		s.done = nil
	}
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

func (s *runningSession) redrawFree() {
	fmt.Printf("\r\x1b[KFree  %s%s",
		formatElapsed(s.machine.Elapsed(time.Now())), statusSuffix(s.machine.Status))
}

// formatElapsed shows a count-up time: minutes and seconds under an hour
// (0:00), then hours too (1:00:00).
func formatElapsed(d time.Duration) string {
	if d < 0 {
		d = 0
	}
	total := int(d.Seconds())
	h, m, sec := total/3600, total%3600/60, total%60
	if h > 0 {
		return fmt.Sprintf("%d:%02d:%02d", h, m, sec)
	}
	return fmt.Sprintf("%d:%02d", m, sec)
}

// formatMinutes words a whole number of minutes: "45 minutes", "1 hour",
// "2 hours", "1 hour 30 minutes".
func formatMinutes(d time.Duration) string {
	total := int(d.Minutes())
	h, m := total/60, total%60
	plural := func(n int, unit string) string {
		if n == 1 {
			return fmt.Sprintf("%d %s", n, unit)
		}
		return fmt.Sprintf("%d %ss", n, unit)
	}
	switch {
	case h == 0:
		return plural(m, "minute")
	case m == 0:
		return plural(h, "hour")
	default:
		return plural(h, "hour") + " " + plural(m, "minute")
	}
}
