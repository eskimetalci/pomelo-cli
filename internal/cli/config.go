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
		Short: "Print a config value",
		Long:  "Print a config value. Keys: " + configKeys,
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
		Long:  "Set a config value. Keys: " + configKeys + ", and auto_advance to set both auto_start keys at once",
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

const configKeys = "default_preset, auto_start_break, auto_start_focus, long_break_enabled, keep_awake, " +
	"free.remind_after_minutes, reminders.enabled, reminders.complete_on_session_end, notifications.enabled"

func getConfigKey(cfg config.Config, key string) (string, error) {
	switch key {
	case "default_preset":
		return cfg.DefaultPreset, nil
	case "auto_start_break":
		return strconv.FormatBool(cfg.AutoStartBreak), nil
	case "auto_start_focus":
		return strconv.FormatBool(cfg.AutoStartFocus), nil
	case "auto_advance": // the old single switch: true when both halves are
		return strconv.FormatBool(cfg.AutoStartBreak && cfg.AutoStartFocus), nil
	case "long_break_enabled":
		return strconv.FormatBool(cfg.LongBreakEnabled), nil
	case "keep_awake":
		return strconv.FormatBool(cfg.KeepAwake), nil
	case "free.remind_after_minutes":
		return strconv.Itoa(cfg.Free.RemindAfterMinutes), nil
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
	case "auto_start_break":
		b, err := boolVal()
		if err != nil {
			return err
		}
		cfg.AutoStartBreak = b
	case "auto_start_focus":
		b, err := boolVal()
		if err != nil {
			return err
		}
		cfg.AutoStartFocus = b
	case "auto_advance":
		b, err := boolVal()
		if err != nil {
			return err
		}
		cfg.AutoStartBreak, cfg.AutoStartFocus = b, b
	case "long_break_enabled":
		b, err := boolVal()
		if err != nil {
			return err
		}
		cfg.LongBreakEnabled = b
	case "keep_awake":
		b, err := boolVal()
		if err != nil {
			return err
		}
		cfg.KeepAwake = b
	case "free.remind_after_minutes":
		n, err := strconv.Atoi(value)
		if err != nil || n < 0 {
			return fmt.Errorf("free.remind_after_minutes must be a whole number of minutes, 0 for never")
		}
		cfg.Free.RemindAfterMinutes = n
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
