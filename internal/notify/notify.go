//go:build darwin

// Package notify fires macOS notifications when a Pomodoro phase
// completes.
package notify

import (
	"context"
	"os/exec"
	"strings"
	"time"
)

// Notify shows a macOS notification banner. It's best-effort: failures are
// silently ignored so a missing/misconfigured `osascript` never interrupts
// the timer.
func Notify(title, message string) {
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()

	script := `on run argv
	display notification (item 2 of argv) with title (item 1 of argv)
end run`
	_ = exec.CommandContext(ctx, "osascript", "-e", script, title, sanitize(message)).Run()
}

// sanitize strips characters that could otherwise break out of the
// AppleScript string literal built by osascript's argv substitution.
func sanitize(s string) string {
	return strings.ReplaceAll(s, "\"", "'")
}
