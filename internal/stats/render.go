package stats

import (
	"fmt"
	"io"

	"github.com/olekukonko/tablewriter"
)

// FormatSeconds renders a duration as e.g. "1h 05m", "42m", or "35s" — the
// seconds form only kicks in under a minute so short sessions (or
// --focus overrides used for testing) don't misleadingly display as "0m".
func FormatSeconds(seconds int) string {
	h := seconds / 3600
	m := (seconds % 3600) / 60
	if h > 0 {
		return fmt.Sprintf("%dh %02dm", h, m)
	}
	if m > 0 {
		return fmt.Sprintf("%dm", m)
	}
	return fmt.Sprintf("%ds", seconds)
}

// Render prints a Summary as a totals block plus per-branch/per-task
// tables to w.
func Render(w io.Writer, rangeLabel string, s Summary) {
	fmt.Fprintf(w, "Focus time (%s)\n", rangeLabel)
	fmt.Fprintf(w, "  Total:    %s\n", FormatSeconds(s.Totals.TotalSeconds))
	fmt.Fprintf(w, "  Sessions: %d\n", s.Totals.SessionCount)
	fmt.Fprintf(w, "  Avg:      %s\n", FormatSeconds(s.Totals.AvgSeconds))
	fmt.Fprintf(w, "  Longest:  %s\n", FormatSeconds(s.Totals.LongestSeconds))
	fmt.Fprintln(w)

	RenderBreakdown(w, "By branch", s.ByBranch)
	fmt.Fprintln(w)
	RenderBreakdown(w, "By task", s.ByTask)
}

// RenderBreakdown prints a single labeled breakdown table (used by `pomelo
// stats --by branch|task` to show just one table instead of both).
func RenderBreakdown(w io.Writer, title string, rows []Breakdown) {
	fmt.Fprintln(w, title+":")
	if len(rows) == 0 {
		fmt.Fprintln(w, "  (no focus segments logged)")
		return
	}

	table := tablewriter.NewWriter(w)
	table.Header("Label", "Time", "Sessions")
	for _, r := range rows {
		table.Append(r.Label, FormatSeconds(r.Seconds), fmt.Sprintf("%d", r.SessionCount))
	}
	table.Render()
}
