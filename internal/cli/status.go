package cli

import (
	"errors"
	"fmt"
	"time"

	"github.com/spf13/cobra"

	"github.com/eskimetalci/pomelo-cli/internal/paths"
	"github.com/eskimetalci/pomelo-cli/internal/timer"
)

func init() {
	rootCmd.AddCommand(&cobra.Command{
		Use:   "status",
		Short: "Show the current focus session, if any (safe to run from any terminal)",
		RunE: func(cmd *cobra.Command, args []string) error {
			statePath, err := paths.StateFile()
			if err != nil {
				return err
			}
			state, err := timer.ReadState(statePath)
			if errors.Is(err, timer.ErrNoState) {
				fmt.Println("No session running.")
				return nil
			}
			if err != nil {
				return err
			}
			if !timer.ProcessAlive(state.PID) {
				cleanupStaleFiles()
				fmt.Println("No session running.")
				return nil
			}

			now := time.Now()
			if state.Mode == timer.ModeFree {
				fmt.Printf("Mode:      free\n")
				fmt.Printf("Status:    %s\n", state.Status)
				fmt.Printf("Elapsed:   %s\n", formatElapsed(state.Elapsed(now)))
			} else {
				fmt.Printf("Phase:     %s (cycle %d/%d)\n", state.Phase, state.CycleNumber, state.CycleLength)
				fmt.Printf("Status:    %s\n", state.Status)
				fmt.Printf("Remaining: %s\n", formatDuration(state.Remaining(now)))
			}
			if state.TaskName != "" {
				fmt.Printf("Task:      %s\n", state.TaskName)
			}
			if state.BranchName != "" {
				fmt.Printf("Branch:    %s (%s)\n", state.BranchName, state.RepoName)
			}
			return nil
		},
	})
}

func formatDuration(d time.Duration) string {
	if d < 0 {
		d = 0
	}
	total := int(d.Seconds())
	return fmt.Sprintf("%02d:%02d", total/60, total%60)
}
