//go:build darwin

package reminders

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os/exec"
	"strings"
	"time"
)

const scriptTimeout = 8 * time.Second

// ErrPermissionDenied is returned when macOS hasn't granted this tool (or
// its terminal) Automation access to Reminders — see System Settings >
// Privacy & Security > Automation.
var ErrPermissionDenied = errors.New("reminders access was denied or timed out — check System Settings > Privacy & Security > Automation and grant access to Reminders")

const fetchScript = `function run() {
  var Reminders = Application("Reminders");
  var lists = Reminders.lists();
  var result = [];
  for (var i = 0; i < lists.length; i++) {
    var items = lists[i].reminders.whose({completed: false})();
    for (var j = 0; j < items.length; j++) {
      result.push({id: items[j].id(), title: items[j].name(), list: lists[i].name()});
    }
  }
  return JSON.stringify(result);
}`

const completeScript = `function run(argv) {
  var Reminders = Application("Reminders");
  var lists = Reminders.lists();
  for (var i = 0; i < lists.length; i++) {
    var items = lists[i].reminders();
    for (var j = 0; j < items.length; j++) {
      if (items[j].id() === argv[0]) {
        items[j].completed = true;
        return "ok";
      }
    }
  }
  return "not_found";
}`

type jxaReminder struct {
	ID    string `json:"id"`
	Title string `json:"title"`
	List  string `json:"list"`
}

// FetchIncomplete returns every incomplete reminder across all lists.
func FetchIncomplete(ctx context.Context) ([]Reminder, error) {
	ctx, cancel := context.WithTimeout(ctx, scriptTimeout)
	defer cancel()

	out, err := exec.CommandContext(ctx, "osascript", "-l", "JavaScript", "-e", fetchScript).Output()
	if err != nil {
		return nil, wrapAppleEventErr(err)
	}

	var parsed []jxaReminder
	if err := json.Unmarshal(out, &parsed); err != nil {
		return nil, fmt.Errorf("parsing reminders output: %w", err)
	}

	result := make([]Reminder, len(parsed))
	for i, r := range parsed {
		result[i] = Reminder{ID: r.ID, Title: r.Title, ListName: r.List}
	}
	return result, nil
}

// Complete marks the reminder with the given persistent id as completed.
func Complete(ctx context.Context, id string) error {
	ctx, cancel := context.WithTimeout(ctx, scriptTimeout)
	defer cancel()

	out, err := exec.CommandContext(ctx, "osascript", "-l", "JavaScript", "-e", completeScript, id).Output()
	if err != nil {
		return wrapAppleEventErr(err)
	}
	if strings.TrimSpace(string(out)) == "not_found" {
		return fmt.Errorf("reminder %s not found (it may have been deleted)", id)
	}
	return nil
}

func wrapAppleEventErr(err error) error {
	var exitErr *exec.ExitError
	if errors.As(err, &exitErr) {
		stderr := string(exitErr.Stderr)
		if strings.Contains(stderr, "-1712") || strings.Contains(stderr, "-1743") ||
			strings.Contains(stderr, "-600") || strings.Contains(stderr, "not allowed") {
			return ErrPermissionDenied
		}
		return fmt.Errorf("osascript failed: %s", strings.TrimSpace(stderr))
	}
	return fmt.Errorf("running osascript: %w", err)
}
