package cli

import (
	"fmt"
	"os"
	"os/exec"
	"strconv"

	"github.com/spf13/cobra"

	"github.com/eskimetalci/pomelo-cli/internal/config"
	"github.com/eskimetalci/pomelo-cli/internal/paths"
)

func init() {
	configCmd := &cobra.Command{
		Use:   "config",
		Short: "View or edit pomelo's configuration",
	}

	configCmd.AddCommand(&cobra.Command{
		Use:   "path",
		Short: "Print the path to config.yaml",
		RunE: func(cmd *cobra.Command, args []string) error {
			path, err := paths.ConfigFile()
			if err != nil {
				return err
			}
			fmt.Println(path)
			return nil
		},
	})

	configCmd.AddCommand(&cobra.Command{
		Use:   "edit",
		Short: "Open config.yaml in $EDITOR",
		RunE: func(cmd *cobra.Command, args []string) error {
			path, err := paths.ConfigFile()
			if err != nil {
				return err
			}
			if _, err := config.Load(); err != nil { // ensure it exists with defaults
				return err
			}
			editor := os.Getenv("EDITOR")
			if editor == "" {
				editor = "vi"
			}
			c := exec.Command(editor, path)
			c.Stdin, c.Stdout, c.Stderr = os.Stdin, os.Stdout, os.Stderr
			return c.Run()
		},
	})

	configCmd.AddCommand(&cobra.Command{
		Use:   "get <key>",
		Short: "Print a config value (default_preset|auto_advance|reminders.enabled|reminders.complete_on_session_end|notifications.enabled)",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			cfg, err := config.Load()
			if err != nil {
				return err
			}
			val, err := getConfigKey(cfg, args[0])
			if err != nil {
				return err
			}
			fmt.Println(val)
			return nil
		},
	})

	configCmd.AddCommand(&cobra.Command{
		Use:   "set <key> <value>",
		Short: "Set a config value",
		Args:  cobra.ExactArgs(2),
		RunE: func(cmd *cobra.Command, args []string) error {
			cfg, err := config.Load()
			if err != nil {
				return err
			}
			if err := setConfigKey(&cfg, args[0], args[1]); err != nil {
				return err
			}
			return config.Save(cfg)
		},
	})

	rootCmd.AddCommand(configCmd)

	rootCmd.AddCommand(&cobra.Command{
		Use:   "presets",
		Short: "List available timer presets",
		RunE: func(cmd *cobra.Command, args []string) error {
			cfg, err := config.Load()
			if err != nil {
				return err
			}
			for name, p := range cfg.Presets {
				marker := "  "
				if name == cfg.DefaultPreset {
					marker = "* "
				}
				fmt.Printf("%s%-10s focus=%dm short_break=%dm long_break=%dm cycle=%d\n",
					marker, name, p.Focus, p.ShortBreak, p.LongBreak, p.CycleLength)
			}
			return nil
		},
	})
}

func getConfigKey(cfg config.Config, key string) (string, error) {
	switch key {
	case "default_preset":
		return cfg.DefaultPreset, nil
	case "auto_advance":
		return strconv.FormatBool(cfg.AutoAdvance), nil
	case "reminders.enabled":
		return strconv.FormatBool(cfg.Reminders.Enabled), nil
	case "reminders.complete_on_session_end":
		return strconv.FormatBool(cfg.Reminders.CompleteOnSessionEnd), nil
	case "notifications.enabled":
		return strconv.FormatBool(cfg.Notifications.Enabled), nil
	default:
		return "", fmt.Errorf("unknown config key %q", key)
	}
}

func setConfigKey(cfg *config.Config, key, value string) error {
	boolVal := func() (bool, error) { return strconv.ParseBool(value) }

	switch key {
	case "default_preset":
		if _, ok := cfg.Presets[value]; !ok {
			return fmt.Errorf("unknown preset %q", value)
		}
		cfg.DefaultPreset = value
	case "auto_advance":
		b, err := boolVal()
		if err != nil {
			return err
		}
		cfg.AutoAdvance = b
	case "reminders.enabled":
		b, err := boolVal()
		if err != nil {
			return err
		}
		cfg.Reminders.Enabled = b
	case "reminders.complete_on_session_end":
		b, err := boolVal()
		if err != nil {
			return err
		}
		cfg.Reminders.CompleteOnSessionEnd = b
	case "notifications.enabled":
		b, err := boolVal()
		if err != nil {
			return err
		}
		cfg.Notifications.Enabled = b
	default:
		return fmt.Errorf("unknown config key %q", key)
	}
	return nil
}
