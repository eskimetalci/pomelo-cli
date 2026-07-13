package cli

import (
	"errors"
	"fmt"

	"github.com/spf13/cobra"

	"github.com/eskimetalci/pomelo-cli/internal/timer"
)

func init() {
	rootCmd.AddCommand(&cobra.Command{
		Use:   "stop",
		Short: "Stop the running focus session and log the final segment",
		RunE: func(cmd *cobra.Command, args []string) error {
			resp, err := sendCommand(timer.Command{Cmd: "stop"})
			if err != nil {
				return err
			}
			if !resp.OK {
				return errors.New(resp.Error)
			}
			fmt.Println("Stopped.")
			return nil
		},
	})
}
