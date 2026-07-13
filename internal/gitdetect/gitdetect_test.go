package gitdetect

import (
	"os"
	"os/exec"
	"path/filepath"
	"testing"
)

func runOK(t *testing.T, dir string, args ...string) {
	t.Helper()
	cmd := exec.Command("git", args...)
	cmd.Dir = dir
	cmd.Env = append(os.Environ(),
		"GIT_AUTHOR_NAME=test", "GIT_AUTHOR_EMAIL=test@example.com",
		"GIT_COMMITTER_NAME=test", "GIT_COMMITTER_EMAIL=test@example.com",
	)
	if out, err := cmd.CombinedOutput(); err != nil {
		t.Fatalf("git %v: %v\n%s", args, err, out)
	}
}

func initRepo(t *testing.T) string {
	t.Helper()
	dir := t.TempDir()
	runOK(t, dir, "init", "-q", "-b", "main")
	if err := os.WriteFile(filepath.Join(dir, "f.txt"), []byte("x"), 0o644); err != nil {
		t.Fatal(err)
	}
	runOK(t, dir, "add", "f.txt")
	runOK(t, dir, "commit", "-q", "-m", "init")
	return dir
}

func TestDetect_PlainRepo(t *testing.T) {
	dir := initRepo(t)
	repo, err := Detect(dir)
	if err != nil {
		t.Fatalf("Detect: %v", err)
	}
	if repo == nil {
		t.Fatal("expected a detected repo, got nil")
	}
	if repo.Branch != "main" {
		t.Errorf("branch = %q, want %q", repo.Branch, "main")
	}
	if repo.Name != filepath.Base(dir) {
		t.Errorf("name = %q, want %q", repo.Name, filepath.Base(dir))
	}
}

func TestDetect_FeatureBranch(t *testing.T) {
	dir := initRepo(t)
	runOK(t, dir, "checkout", "-q", "-b", "feature/foo")

	repo, err := Detect(dir)
	if err != nil {
		t.Fatalf("Detect: %v", err)
	}
	if repo == nil || repo.Branch != "feature/foo" {
		t.Fatalf("got %+v, want branch feature/foo", repo)
	}
}

func TestDetect_DetachedHead(t *testing.T) {
	dir := initRepo(t)
	out, err := exec.Command("git", "-C", dir, "rev-parse", "HEAD").Output()
	if err != nil {
		t.Fatal(err)
	}
	sha := string(out)
	runOK(t, dir, "checkout", "-q", string([]byte(sha)[:7]))

	repo, err := Detect(dir)
	if err != nil {
		t.Fatalf("Detect: %v", err)
	}
	if repo == nil {
		t.Fatal("expected a detected repo in detached HEAD state")
	}
	if len(repo.Branch) == 0 {
		t.Error("expected a non-empty short SHA for detached HEAD")
	}
}

func TestDetect_Worktree(t *testing.T) {
	dir := initRepo(t)
	worktreeDir := filepath.Join(t.TempDir(), "wt")
	runOK(t, dir, "worktree", "add", "-q", "-b", "wt-branch", worktreeDir)

	repo, err := Detect(worktreeDir)
	if err != nil {
		t.Fatalf("Detect: %v", err)
	}
	if repo == nil || repo.Branch != "wt-branch" {
		t.Fatalf("got %+v, want branch wt-branch", repo)
	}
}

func TestDetect_NoRepo(t *testing.T) {
	dir := t.TempDir()
	repo, err := Detect(dir)
	if err != nil {
		t.Fatalf("Detect: %v", err)
	}
	if repo != nil {
		t.Fatalf("expected nil repo outside a git repository, got %+v", repo)
	}
}
