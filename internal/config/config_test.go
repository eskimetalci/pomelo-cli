package config

import "testing"

func TestParse_Defaults(t *testing.T) {
	cfg, err := parse([]byte("default_preset: sprint\n"))
	if err != nil {
		t.Fatal(err)
	}
	if cfg.DefaultPreset != "sprint" {
		t.Errorf("DefaultPreset = %q", cfg.DefaultPreset)
	}
	if !cfg.AutoStartBreak || !cfg.AutoStartFocus || !cfg.LongBreakEnabled {
		t.Errorf("missing keys should keep their defaults, got %+v", cfg)
	}
	if cfg.KeepAwake || cfg.Free.RemindAfterMinutes != 0 {
		t.Errorf("keep_awake and the free reminder should be off by default, got %+v", cfg)
	}
}

func TestParse_OldAutoAdvanceSetsBothHalves(t *testing.T) {
	cfg, err := parse([]byte("auto_advance: false\n"))
	if err != nil {
		t.Fatal(err)
	}
	if cfg.AutoStartBreak || cfg.AutoStartFocus {
		t.Errorf("auto_advance: false should turn both off, got break=%v focus=%v", cfg.AutoStartBreak, cfg.AutoStartFocus)
	}
}

func TestParse_NewKeysWinOverOldAutoAdvance(t *testing.T) {
	cfg, err := parse([]byte("auto_advance: false\nauto_start_break: true\n"))
	if err != nil {
		t.Fatal(err)
	}
	if !cfg.AutoStartBreak {
		t.Error("auto_start_break: true should win over auto_advance: false")
	}
	if cfg.AutoStartFocus {
		t.Error("auto_start_focus is not in the file, so auto_advance: false should apply")
	}
}

func TestParse_NegativeReminderIsOff(t *testing.T) {
	cfg, err := parse([]byte("free:\n  remind_after_minutes: -5\n"))
	if err != nil {
		t.Fatal(err)
	}
	if cfg.Free.RemindAfterMinutes != 0 {
		t.Errorf("RemindAfterMinutes = %d, want 0", cfg.Free.RemindAfterMinutes)
	}
}

func TestPreset_AcceptsTheAppsId(t *testing.T) {
	cfg := Default()
	app, err := cfg.Preset("deep_work")
	if err != nil {
		t.Fatal(err)
	}
	if app != cfg.Presets["deepWork"] {
		t.Errorf("deep_work = %+v, want the deepWork preset", app)
	}
	if _, err := cfg.Preset("nope"); err == nil {
		t.Error("an unknown preset should be an error")
	}
}

func TestDefault_SprintMatchesTheApp(t *testing.T) {
	if got := Default().Presets["sprint"].ShortBreak; got != 2 {
		t.Errorf("sprint short break = %d minutes, want 2 as in the app", got)
	}
}
