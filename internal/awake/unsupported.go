//go:build !darwin

package awake

import "errors"

// Hold is not available outside macOS.
func Hold(pid int) error {
	return errors.New("keep awake is only available on macOS")
}
