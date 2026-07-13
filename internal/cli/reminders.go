package cli

import (
	"context"
	"fmt"
	"time"

	"github.com/spf13/cobra"

	"github.com/eskimetalci/pomelo-cli/internal/reminders"
)

func init() {
	remindersCmd := &cobra.Command{
		Use:   "reminders",
		Short: "Interact with the macOS Reminders app",
	}
	remindersCmd.AddCommand(&cobra.Command{
		Use:   "list",
		Short: "List incomplete reminders",
		RunE: func(cmd *cobra.Command, args []string) error {
			ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
			defer cancel()

			list, err := reminders.FetchIncomplete(ctx)
			if err != nil {
				return err
			}
			if len(list) == 0 {
				fmt.Println("No incomplete reminders.")
				return nil
			}
			for _, r := range list {
				fmt.Printf("%-40s [%s]\n", r.Title, r.ListName)
			}
			return nil
		},
	})
	rootCmd.AddCommand(remindersCmd)
}
