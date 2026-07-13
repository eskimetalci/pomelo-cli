//go:build !darwin

package reminders

import (
	"context"
	"errors"
)

// ErrUnsupported is returned on non-macOS platforms, where there's no
// Reminders app to integrate with.
var ErrUnsupported = errors.New("reminders integration is only supported on macOS")

func FetchIncomplete(ctx context.Context) ([]Reminder, error) {
	return nil, ErrUnsupported
}

func Complete(ctx context.Context, id string) error {
	return ErrUnsupported
}
