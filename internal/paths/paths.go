// Package paths resolves the on-disk locations pomelo uses for config,
// persistent data, and ephemeral runtime state.
package paths

import (
	"os"
	"path/filepath"
)

// ConfigDir returns ~/.config/pomelo, creating it if necessary.
func ConfigDir() (string, error) {
	home, err := os.UserHomeDir()
	if err != nil {
		return "", err
	}
	dir := filepath.Join(home, ".config", "pomelo")
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return "", err
	}
	return dir, nil
}

// ConfigFile returns ~/.config/pomelo/config.yaml.
func ConfigFile() (string, error) {
	dir, err := ConfigDir()
	if err != nil {
		return "", err
	}
	return filepath.Join(dir, "config.yaml"), nil
}

// DataDir returns ~/Library/Application Support/pomelo, creating it if necessary.
func DataDir() (string, error) {
	home, err := os.UserHomeDir()
	if err != nil {
		return "", err
	}
	dir := filepath.Join(home, "Library", "Application Support", "pomelo")
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return "", err
	}
	return dir, nil
}

// DBFile returns the path to the SQLite database file.
func DBFile() (string, error) {
	dir, err := DataDir()
	if err != nil {
		return "", err
	}
	return filepath.Join(dir, "pomelo.db"), nil
}

// RunDir returns .../pomelo/run, creating it if necessary. It holds the
// ephemeral control socket and state file for an in-progress session.
func RunDir() (string, error) {
	dir, err := DataDir()
	if err != nil {
		return "", err
	}
	runDir := filepath.Join(dir, "run")
	if err := os.MkdirAll(runDir, 0o755); err != nil {
		return "", err
	}
	return runDir, nil
}

// SocketFile returns the path to the control-plane Unix domain socket.
func SocketFile() (string, error) {
	dir, err := RunDir()
	if err != nil {
		return "", err
	}
	return filepath.Join(dir, "control.sock"), nil
}

// StateFile returns the path to the JSON state file describing the
// current/last session.
func StateFile() (string, error) {
	dir, err := RunDir()
	if err != nil {
		return "", err
	}
	return filepath.Join(dir, "state.json"), nil
}
