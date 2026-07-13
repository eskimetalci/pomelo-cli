package cli

import (
	"github.com/eskimetalci/pomelo-cli/internal/paths"
	"github.com/eskimetalci/pomelo-cli/internal/storage"
)

// openDB opens pomelo's SQLite database at its standard location.
func openDB() (*storage.DB, error) {
	path, err := paths.DBFile()
	if err != nil {
		return nil, err
	}
	return storage.Open(path)
}
