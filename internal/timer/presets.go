package timer

import "github.com/eskimetalci/pomelo-cli/internal/config"

// ConfigFromPreset builds a timer Config from a resolved preset and the
// auto-advance toggle (kept separate since it's a session-level choice,
// not part of the preset's duration numbers).
func ConfigFromPreset(p config.Preset, autoAdvance bool) Config {
	return Config{
		FocusMinutes:      p.Focus,
		ShortBreakMinutes: p.ShortBreak,
		LongBreakMinutes:  p.LongBreak,
		CycleLength:       p.CycleLength,
		AutoAdvance:       autoAdvance,
	}
}
