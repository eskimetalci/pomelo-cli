package timer

import "github.com/eskimetalci/pomelo-cli/internal/config"

// ConfigFromPreset builds a Pomodoro timer Config from a resolved preset
// and the session-level toggles in cfg (kept separate from the preset,
// which is only a set of durations).
func ConfigFromPreset(p config.Preset, cfg config.Config) Config {
	return Config{
		Mode:              ModePomodoro,
		FocusMinutes:      p.Focus,
		ShortBreakMinutes: p.ShortBreak,
		LongBreakMinutes:  p.LongBreak,
		CycleLength:       p.CycleLength,
		LongBreakEnabled:  cfg.LongBreakEnabled,
		AutoStartBreak:    cfg.AutoStartBreak,
		AutoStartFocus:    cfg.AutoStartFocus,
	}
}

// FreeConfig is the Config of a free session: one count-up focus phase.
func FreeConfig() Config {
	return Config{Mode: ModeFree, CycleLength: 1}
}
