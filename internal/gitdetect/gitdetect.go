// Package gitdetect resolves the git repository root and current branch
// for a given working directory, so pomelo can auto-attribute a focus
// session to "wherever you're currently working" with no user action.
package gitdetect

import (
	"context"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"
)

// Repo identifies a detected git repository and its current branch.
type Repo struct {
	Path   string // absolute repo root (dir containing .git)
	Name   string // basename(Path), for display
	Branch string // current branch name, or short SHA if HEAD is detached
}

const detectTimeout = 3 * time.Second

// Detect resolves the repo root and current branch for dir. It returns
// (nil, nil) — not an error — when dir isn't inside a git repository, so
// callers can simply log sessions without branch attribution.
func Detect(dir string) (*Repo, error) {
	if _, err := exec.LookPath("git"); err != nil {
		return manualDetect(dir)
	}

	ctx, cancel := context.WithTimeout(context.Background(), detectTimeout)
	defer cancel()

	if !runGitOK(ctx, dir, "rev-parse", "--is-inside-work-tree") {
		return nil, nil
	}

	root, ok := runGit(ctx, dir, "rev-parse", "--show-toplevel")
	if !ok {
		return nil, nil
	}

	branch, ok := runGit(ctx, dir, "symbolic-ref", "--short", "HEAD")
	if !ok {
		// Detached HEAD: fall back to a short commit SHA.
		branch, ok = runGit(ctx, dir, "rev-parse", "--short", "HEAD")
		if !ok {
			return nil, nil
		}
	}

	return &Repo{
		Path:   root,
		Name:   filepath.Base(root),
		Branch: branch,
	}, nil
}

func runGit(ctx context.Context, dir string, args ...string) (string, bool) {
	cmd := exec.CommandContext(ctx, "git", args...)
	cmd.Dir = dir
	out, err := cmd.Output()
	if err != nil {
		return "", false
	}
	return strings.TrimSpace(string(out)), true
}

func runGitOK(ctx context.Context, dir string, args ...string) bool {
	_, ok := runGit(ctx, dir, args...)
	return ok
}

// manualDetect is a last-resort fallback for when the git binary isn't on
// PATH at all: it walks up from dir looking for a .git entry and reads
// HEAD directly, handling both a plain repo (.git is a directory) and a
// worktree (.git is a file containing "gitdir: <path>").
func manualDetect(dir string) (*Repo, error) {
	root, gitEntry, err := findGitEntry(dir)
	if err != nil || root == "" {
		return nil, nil
	}

	headPath := filepath.Join(gitEntry, "HEAD")
	info, err := os.Stat(gitEntry)
	if err != nil {
		return nil, nil
	}
	if !info.IsDir() {
		// .git is a file: "gitdir: <path-to-real-git-dir>" (worktrees).
		data, err := os.ReadFile(gitEntry)
		if err != nil {
			return nil, nil
		}
		line := strings.TrimSpace(string(data))
		const prefix = "gitdir:"
		if !strings.HasPrefix(line, prefix) {
			return nil, nil
		}
		realGitDir := strings.TrimSpace(strings.TrimPrefix(line, prefix))
		if !filepath.IsAbs(realGitDir) {
			realGitDir = filepath.Join(filepath.Dir(gitEntry), realGitDir)
		}
		headPath = filepath.Join(realGitDir, "HEAD")
	}

	headData, err := os.ReadFile(headPath)
	if err != nil {
		return nil, nil
	}
	head := strings.TrimSpace(string(headData))

	const refPrefix = "ref: refs/heads/"
	var branch string
	if strings.HasPrefix(head, refPrefix) {
		branch = strings.TrimPrefix(head, refPrefix)
	} else if len(head) >= 7 {
		branch = head[:7] // detached HEAD: short SHA
	} else {
		branch = head
	}

	return &Repo{
		Path:   root,
		Name:   filepath.Base(root),
		Branch: branch,
	}, nil
}

// findGitEntry walks up from dir looking for a .git file or directory,
// returning the containing directory (repo root) and the .git path itself.
func findGitEntry(dir string) (root string, gitEntry string, err error) {
	cur, err := filepath.Abs(dir)
	if err != nil {
		return "", "", err
	}
	for {
		candidate := filepath.Join(cur, ".git")
		if _, statErr := os.Stat(candidate); statErr == nil {
			return cur, candidate, nil
		}
		parent := filepath.Dir(cur)
		if parent == cur {
			return "", "", nil
		}
		cur = parent
	}
}
