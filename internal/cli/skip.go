package cli

import (
	"errors"
	"fmt"

	"github.com/spf13/cobra"

	"github.com/eskimetalci/pomelo-cli/internal/timer"
)

func init() {
	rootCmd.AddCommand(&cobra.Command{
		Use:   "skip",
		Short: "Skip to the next phase immediately",
		RunE: func(cmd *cobra.Command, args []string) error {
			resp, err := sendCommand(timer.Command{Cmd: "skip"})
			if err != nil {
				return err
			}
			if !resp.OK {
				return errors.New(resp.Error)
			}
			fmt.Println(resp.Message)
			return nil
		},
	})
}
