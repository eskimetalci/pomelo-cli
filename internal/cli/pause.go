package cli

import (
	"errors"
	"fmt"

	"github.com/spf13/cobra"

	"github.com/eskimetalci/pomelo-cli/internal/timer"
)

func init() {
	rootCmd.AddCommand(&cobra.Command{
		Use:   "pause",
		Short: "Pause the running focus session",
		RunE: func(cmd *cobra.Command, args []string) error {
			resp, err := sendCommand(timer.Command{Cmd: "pause"})
			if err != nil {
				return err
			}
			if !resp.OK {
				return errors.New(resp.Error)
			}
			fmt.Println("Paused.")
			return nil
		},
	})
}
