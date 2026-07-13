package cli

import (
	"fmt"

	"github.com/spf13/cobra"
)

func init() {
	rootCmd.AddCommand(&cobra.Command{
		Use:   "version",
		Short: "Print pomelo's version",
		RunE: func(cmd *cobra.Command, args []string) error {
			fmt.Println("pomelo " + version)
			return nil
		},
	})
}
