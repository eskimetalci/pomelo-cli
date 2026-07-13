package storage

import "fmt"

// GetOrCreateBranch returns the id of the branch row (repoID, name),
// creating it if it doesn't already exist.
func (d *DB) GetOrCreateBranch(repoID int64, name string) (int64, error) {
	var id int64
	err := d.conn.QueryRow(
		`SELECT id FROM branches WHERE repo_id = ? AND name = ?`, repoID, name,
	).Scan(&id)
	if err == nil {
		return id, nil
	}

	res, err := d.conn.Exec(
		`INSERT INTO branches (repo_id, name) VALUES (?, ?)`, repoID, name,
	)
	if err != nil {
		return 0, fmt.Errorf("creating branch %q: %w", name, err)
	}
	return res.LastInsertId()
}

// BranchRef identifies a resolved repo+branch pair for display purposes.
type BranchRef struct {
	RepoID     int64
	RepoName   string
	RepoPath   string
	BranchID   int64
	BranchName string
}
