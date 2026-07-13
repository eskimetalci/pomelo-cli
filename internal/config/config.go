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

// Config is the full contents of config.yaml.
type Config struct {
	DefaultPreset string             `yaml:"default_preset"`
	AutoAdvance   bool               `yaml:"auto_advance"`
	Presets       map[string]Preset  `yaml:"presets"`
	Reminders     RemindersConfig    `yaml:"reminders"`
	Notifications NotificationsConfig `yaml:"notifications"`
}

// Default returns pomelo's built-in defaults, mirroring the presets from
// the original pomelo_remake Flutter app's timer_preset.dart.
func Default() Config {
	return Config{
		DefaultPreset: "classic",
		AutoAdvance:   true,
		Presets: map[string]Preset{
			"classic":  {Focus: 25, ShortBreak: 5, LongBreak: 15, CycleLength: 4},
			"deepWork": {Focus: 50, ShortBreak: 10, LongBreak: 30, CycleLength: 3},
			"sprint":   {Focus: 15, ShortBreak: 5, LongBreak: 15, CycleLength: 5},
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

	cfg := Default()
	if err := yaml.Unmarshal(data, &cfg); err != nil {
		return Config{}, fmt.Errorf("parsing %s: %w", path, err)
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
	return Preset{}, fmt.Errorf("unknown preset %q (available: %s)", name, validPresetNames(c))
}

func validPresetNames(c Config) string {
	names := make([]string, 0, len(c.Presets))
	for n := range c.Presets {
		names = append(names, n)
	}
	return fmt.Sprint(names)
}
