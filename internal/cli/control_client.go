package cli

import (
	"errors"
	"fmt"
	"os"

	"github.com/eskimetalci/pomelo-cli/internal/paths"
	"github.com/eskimetalci/pomelo-cli/internal/timer"
)

// errNoSession is returned by sendCommand when there's no running session to
// control (either no state file, or a state file left behind by a process
// that's no longer alive).
var errNoSession = errors.New("no focus session is currently running (start one with `pomelo start`)")

// sendCommand delivers cmd to the owning `pomelo start` process's control
// socket and returns its response.
func sendCommand(cmd timer.Command) (timer.Response, error) {
	statePath, err := paths.StateFile()
	if err != nil {
		return timer.Response{}, err
	}
	state, err := timer.ReadState(statePath)
	if errors.Is(err, timer.ErrNoState) {
		return timer.Response{}, errNoSession
	}
	if err != nil {
		return timer.Response{}, err
	}
	if !timer.ProcessAlive(state.PID) {
		cleanupStaleFiles()
		return timer.Response{}, errNoSession
	}

	socketPath, err := paths.SocketFile()
	if err != nil {
		return timer.Response{}, err
	}
	resp, err := timer.SendCommand(socketPath, cmd)
	if err != nil {
		return timer.Response{}, fmt.Errorf("%w: %v", errNoSession, err)
	}
	return resp, nil
}

// cleanupStaleFiles removes a state/socket pair left behind by a process
// that's no longer running (e.g. the terminal was closed and SIGHUP fired
// before the process could clean up).
func cleanupStaleFiles() {
	if statePath, err := paths.StateFile(); err == nil {
		os.Remove(statePath)
	}
	if socketPath, err := paths.SocketFile(); err == nil {
		os.Remove(socketPath)
	}
}
