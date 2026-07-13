// Package stats aggregates logged focus segments into the totals and
// per-branch/per-task breakdowns shown by `pomelo stats`.
package stats

import (
	"sort"

	"github.com/eskimetalci/pomelo-cli/internal/storage"
)

const untaggedLabel = "(no task)"
const noBranchLabel = "(no branch)"

// Totals summarizes overall focus time for a range.
type Totals struct {
	TotalSeconds   int
	SessionCount   int
	AvgSeconds     int
	LongestSeconds int
}

// Breakdown is one row of a per-branch or per-task table.
type Breakdown struct {
	Label        string
	Seconds      int
	SessionCount int
}

// Summary is the full result of aggregating a set of focus segments.
type Summary struct {
	Totals   Totals
	ByBranch []Breakdown
	ByTask   []Breakdown
}

type aggEntry struct {
	label    string
	seconds  int
	sessions map[string]struct{}
}

// Aggregate computes totals and per-branch/per-task breakdowns from a set
// of focus-phase segments (as returned by storage.FocusSegmentsSince).
func Aggregate(records []storage.FocusSegmentRecord) Summary {
	sessionSet := make(map[string]struct{})
	branchAgg := make(map[string]*aggEntry)
	taskAgg := make(map[string]*aggEntry)

	total := 0
	longest := 0

	for _, r := range records {
		total += r.DurationSeconds
		if r.DurationSeconds > longest {
			longest = r.DurationSeconds
		}
		sessionSet[r.SessionUID] = struct{}{}

		addTo(branchAgg, branchLabel(r), r)
		addTo(taskAgg, taskLabel(r), r)
	}

	sessionCount := len(sessionSet)
	avg := 0
	if sessionCount > 0 {
		avg = total / sessionCount
	}

	return Summary{
		Totals: Totals{
			TotalSeconds:   total,
			SessionCount:   sessionCount,
			AvgSeconds:     avg,
			LongestSeconds: longest,
		},
		ByBranch: sortedBreakdowns(branchAgg),
		ByTask:   sortedBreakdowns(taskAgg),
	}
}

func addTo(agg map[string]*aggEntry, label string, r storage.FocusSegmentRecord) {
	e, ok := agg[label]
	if !ok {
		e = &aggEntry{label: label, sessions: make(map[string]struct{})}
		agg[label] = e
	}
	e.seconds += r.DurationSeconds
	e.sessions[r.SessionUID] = struct{}{}
}

func sortedBreakdowns(agg map[string]*aggEntry) []Breakdown {
	out := make([]Breakdown, 0, len(agg))
	for _, e := range agg {
		out = append(out, Breakdown{Label: e.label, Seconds: e.seconds, SessionCount: len(e.sessions)})
	}
	sort.Slice(out, func(i, j int) bool { return out[i].Seconds > out[j].Seconds })
	return out
}

func branchLabel(r storage.FocusSegmentRecord) string {
	if !r.BranchName.Valid {
		return noBranchLabel
	}
	if r.RepoName.Valid {
		return r.RepoName.String + ":" + r.BranchName.String
	}
	return r.BranchName.String
}

func taskLabel(r storage.FocusSegmentRecord) string {
	if !r.TaskName.Valid {
		return untaggedLabel
	}
	return r.TaskName.String
}
