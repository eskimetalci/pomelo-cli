package storage

import "fmt"

// GetOrCreateRepo returns the id of the repo row for path, creating it
// (with name) if it doesn't already exist.
func (d *DB) GetOrCreateRepo(path, name string) (int64, error) {
	var id int64
	err := d.conn.QueryRow(`SELECT id FROM repos WHERE path = ?`, path).Scan(&id)
	if err == nil {
		return id, nil
	}

	res, err := d.conn.Exec(`INSERT INTO repos (path, name) VALUES (?, ?)`, path, name)
	if err != nil {
		return 0, fmt.Errorf("creating repo %q: %w", path, err)
	}
	return res.LastInsertId()
}
