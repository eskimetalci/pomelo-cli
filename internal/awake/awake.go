//go:build darwin

// Package awake keeps the Mac from sleeping while a session runs.
package awake

import (
	"os/exec"
	"strconv"
)

// Hold stops the Mac and its display from sleeping until the process with
// pid exits. It hands the job to caffeinate, which watches that process
// itself, so the hold ends even if pomelo is killed.
func Hold(pid int) error {
	cmd := exec.Command("caffeinate", "-d", "-i", "-w", strconv.Itoa(pid))
	if err := cmd.Start(); err != nil {
		return err
	}
	go func() { _ = cmd.Wait() }()
	return nil
}
