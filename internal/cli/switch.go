package cli

import (
	"errors"
	"fmt"
	"strings"

	"github.com/spf13/cobra"

	"github.com/eskimetalci/pomelo-cli/internal/timer"
)

func init() {
	rootCmd.AddCommand(&cobra.Command{
		Use:   "switch <task>",
		Short: "Close the current segment and start logging against a new task",
		Args:  cobra.MinimumNArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			task := strings.TrimSpace(strings.Join(args, " "))
			resp, err := sendCommand(timer.Command{Cmd: "switch", Task: task})
			if err != nil {
				return err
			}
			if !resp.OK {
				return errors.New(resp.Error)
			}
			fmt.Printf("Switched to task %q.\n", task)
			return nil
		},
	})
}
