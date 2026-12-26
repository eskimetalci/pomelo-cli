package cli

import (
	"testing"
	"time"
)

func TestFormatElapsed(t *testing.T) {
	cases := map[time.Duration]string{
		0:                              "0:00",
		59 * time.Second:               "0:59",
		12*time.Minute + 5*time.Second: "12:05",
		time.Hour:                      "1:00:00",
		8*time.Hour - time.Second:      "7:59:59",
		-time.Second:                   "0:00",
	}
	for d, want := range cases {
		if got := formatElapsed(d); got != want {
			t.Errorf("formatElapsed(%v) = %q, want %q", d, got, want)
		}
	}
}

func TestFormatMinutes(t *testing.T) {
	cases := map[time.Duration]string{
		time.Minute:      "1 minute",
		45 * time.Minute: "45 minutes",
		60 * time.Minute: "1 hour",
		90 * time.Minute: "1 hour 30 minutes",
		2 * time.Hour:    "2 hours",
	}
	for d, want := range cases {
		if got := formatMinutes(d); got != want {
			t.Errorf("formatMinutes(%v) = %q, want %q", d, got, want)
		}
	}
}
