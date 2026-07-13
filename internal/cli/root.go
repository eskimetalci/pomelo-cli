// Package cli wires up pomelo's cobra command tree.
package cli

import (
	"fmt"
	"os"

	"github.com/spf13/cobra"
)

// version is set at build time via -ldflags "-X .../internal/cli.version=...".
var version = "dev"

var rootCmd = &cobra.Command{
	Use:   "pomelo",
	Short: "A git-aware Pomodoro focus timer",
	Long: `pomelo is a Pomodoro-style focus timer that automatically attributes
logged time to the git branch (and, optionally, a freeform task) you were
working on, and reports statistics on where your focus time went.`,
	SilenceUsage: true,
}

// Execute runs the root command; called from cmd/pomelo/main.go.
func Execute() {
	if err := rootCmd.Execute(); err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		os.Exit(1)
	}
}
