package cli

import (
	"fmt"
	"os"
	"strings"
	"time"

	"github.com/spf13/cobra"

	"github.com/eskimetalci/pomelo-cli/internal/stats"
	"github.com/eskimetalci/pomelo-cli/internal/storage"
)

var (
	statsBy   string
	statsRepo string
)

func init() {
	cmd := &cobra.Command{
		Use:     "stats [today|week|month]",
		Aliases: []string{"st"},
		Short:   "Show focus-time statistics (default: today)",
		Args:    cobra.MaximumNArgs(1),
		RunE:    runStats,
	}
	cmd.Flags().StringVar(&statsBy, "by", "", "restrict output to one breakdown: branch|task")
	cmd.Flags().StringVar(&statsRepo, "repo", "", "filter to segments from one repo")
	rootCmd.AddCommand(cmd)
}

func runStats(cmd *cobra.Command, args []string) error {
	rangeArg := "today"
	if len(args) == 1 {
		rangeArg = args[0]
	}

	since, err := rangeSince(rangeArg)
	if err != nil {
		return err
	}

	db, err := openDB()
	if err != nil {
		return err
	}
	defer db.Close()

	records, err := db.FocusSegmentsSince(since)
	if err != nil {
		return err
	}
	if statsRepo != "" {
		records = filterByRepo(records, statsRepo)
	}

	summary := stats.Aggregate(records)

	switch strings.ToLower(statsBy) {
	case "":
		stats.Render(os.Stdout, rangeArg, summary)
	case "branch":
		printTotalsLine(rangeArg, summary)
		stats.RenderBreakdown(os.Stdout, "By branch", summary.ByBranch)
	case "task":
		printTotalsLine(rangeArg, summary)
		stats.RenderBreakdown(os.Stdout, "By task", summary.ByTask)
	default:
		return fmt.Errorf("unknown --by value %q (expected branch or task)", statsBy)
	}
	return nil
}

func rangeSince(rangeArg string) (time.Time, error) {
	now := time.Now()
	switch rangeArg {
	case "today":
		return time.Date(now.Year(), now.Month(), now.Day(), 0, 0, 0, 0, now.Location()), nil
	case "week":
		return now.AddDate(0, 0, -7), nil
	case "month":
		return now.AddDate(0, 0, -30), nil
	default:
		return time.Time{}, fmt.Errorf("unknown range %q (expected today, week, or month)", rangeArg)
	}
}

func filterByRepo(records []storage.FocusSegmentRecord, repo string) []storage.FocusSegmentRecord {
	filtered := make([]storage.FocusSegmentRecord, 0, len(records))
	for _, r := range records {
		if r.RepoName.Valid && r.RepoName.String == repo {
			filtered = append(filtered, r)
		}
	}
	return filtered
}

func printTotalsLine(rangeArg string, s stats.Summary) {
	fmt.Printf("Focus time (%s): %s across %d sessions\n\n",
		rangeArg, stats.FormatSeconds(s.Totals.TotalSeconds), s.Totals.SessionCount)
}
