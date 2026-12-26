// Package config loads and persists pomelo's user configuration
// (~/.config/pomelo/config.yaml), including timer presets and toggles.
package config

import (
	"fmt"
	"os"

	"gopkg.in/yaml.v3"

	"github.com/eskimetalci/pomelo-cli/internal/paths"
)

// Preset describes one named timer configuration.
type Preset struct {
	Focus       int `yaml:"focus"`
	ShortBreak  int `yaml:"short_break"`
	LongBreak   int `yaml:"long_break"`
	CycleLength int `yaml:"cycle"`
}

// RemindersConfig controls the macOS Reminders integration.
type RemindersConfig struct {
	Enabled              bool `yaml:"enabled"`
	CompleteOnSessionEnd bool `yaml:"complete_on_session_end"`
}

// NotificationsConfig controls OS notifications on phase completion.
type NotificationsConfig struct {
	Enabled bool `yaml:"enabled"`
}

// FreeConfig controls free (count-up) sessions.
type FreeConfig struct {
	// RemindAfterMinutes sends one notification after this much focus
	// time in a free session. 0 means no reminder.
	RemindAfterMinutes int `yaml:"remind_after_minutes"`
}

// Config is the full contents of config.yaml.
type Config struct {
	DefaultPreset string `yaml:"default_preset"`
	// AutoStartBreak starts the break when a focus phase ends;
	// AutoStartFocus starts the next focus phase when a break ends.
	AutoStartBreak bool `yaml:"auto_start_break"`
	AutoStartFocus bool `yaml:"auto_start_focus"`
	// LongBreakEnabled false makes every break a short one.
	LongBreakEnabled bool `yaml:"long_break_enabled"`
	// KeepAwake stops the Mac and its display from sleeping while a
	// session runs.
	KeepAwake     bool                `yaml:"keep_awake"`
	Free          FreeConfig          `yaml:"free"`
	Presets       map[string]Preset   `yaml:"presets"`
	Reminders     RemindersConfig     `yaml:"reminders"`
	Notifications NotificationsConfig `yaml:"notifications"`
}

// presetAliases maps the Pomelo app's preset ids to pomelo's names.
var presetAliases = map[string]string{"deep_work": "deepWork"}

// Default returns pomelo's built-in defaults, mirroring the presets from
// the Pomelo app's timer_preset.dart.
func Default() Config {
	return Config{
		DefaultPreset:    "classic",
		AutoStartBreak:   true,
		AutoStartFocus:   true,
		LongBreakEnabled: true,
		Presets: map[string]Preset{
			"classic":  {Focus: 25, ShortBreak: 5, LongBreak: 15, CycleLength: 4},
			"deepWork": {Focus: 50, ShortBreak: 10, LongBreak: 30, CycleLength: 3},
			"sprint":   {Focus: 15, ShortBreak: 2, LongBreak: 15, CycleLength: 5},
			"beginner": {Focus: 15, ShortBreak: 8, LongBreak: 20, CycleLength: 3},
			"hardcore": {Focus: 90, ShortBreak: 15, LongBreak: 30, CycleLength: 2},
		},
		Reminders: RemindersConfig{
			Enabled:              true,
			CompleteOnSessionEnd: true,
		},
		Notifications: NotificationsConfig{
			Enabled: true,
		},
	}
}

// Load reads config.yaml, creating it with defaults on first use.
func Load() (Config, error) {
	path, err := paths.ConfigFile()
	if err != nil {
		return Config{}, err
	}

	data, err := os.ReadFile(path)
	if os.IsNotExist(err) {
		cfg := Default()
		if err := Save(cfg); err != nil {
			return Config{}, err
		}
		return cfg, nil
	}
	if err != nil {
		return Config{}, err
	}

	cfg, err := parse(data)
	if err != nil {
		return Config{}, fmt.Errorf("parsing %s: %w", path, err)
	}
	return cfg, nil
}

// parse reads config.yaml's contents over the defaults. A file written
// before auto_advance was split in two still has that key: it sets both
// auto_start_break and auto_start_focus unless they are there too.
func parse(data []byte) (Config, error) {
	cfg := Default()
	if err := yaml.Unmarshal(data, &cfg); err != nil {
		return Config{}, err
	}

	var legacy struct {
		AutoAdvance    *bool `yaml:"auto_advance"`
		AutoStartBreak *bool `yaml:"auto_start_break"`
		AutoStartFocus *bool `yaml:"auto_start_focus"`
	}
	if err := yaml.Unmarshal(data, &legacy); err != nil {
		return Config{}, err
	}
	if legacy.AutoAdvance != nil {
		if legacy.AutoStartBreak == nil {
			cfg.AutoStartBreak = *legacy.AutoAdvance
		}
		if legacy.AutoStartFocus == nil {
			cfg.AutoStartFocus = *legacy.AutoAdvance
		}
	}
	if cfg.Free.RemindAfterMinutes < 0 {
		cfg.Free.RemindAfterMinutes = 0
	}
	return cfg, nil
}

// Save writes cfg to config.yaml.
func Save(cfg Config) error {
	path, err := paths.ConfigFile()
	if err != nil {
		return err
	}
	data, err := yaml.Marshal(cfg)
	if err != nil {
		return err
	}
	return os.WriteFile(path, data, 0o644)
}

// Preset resolves a preset by name, returning an error listing valid names
// if it doesn't exist.
func (c Config) Preset(name string) (Preset, error) {
	if p, ok := c.Presets[name]; ok {
		return p, nil
	}
	if alias, ok := presetAliases[name]; ok {
		if p, ok := c.Presets[alias]; ok {
			return p, nil
		}
	}
	return Preset{}, fmt.Errorf("unknown preset %q (available: %s)", name, validPresetNames(c))
}

func validPresetNames(c Config) string {
	names := make([]string, 0, len(c.Presets))
	for n := range c.Presets {
		names = append(names, n)
	}
	return fmt.Sprint(names)
}
