package main

import (
	"os"
	"os/exec"
	"path/filepath"
	"testing"
)

func writeFile(t *testing.T, path, body string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte(body), 0o644); err != nil {
		t.Fatal(err)
	}
}

func git(t *testing.T, dir string, args ...string) {
	t.Helper()
	full := append([]string{"-C", dir, "-c", "core.hooksPath=/dev/null", "-c", "user.name=kamalbuilds", "-c", "user.email=geniusamansingh@gmail.com"}, args...)
	cmd := exec.Command("git", full...)
	if out, err := cmd.CombinedOutput(); err != nil {
		t.Fatalf("git %v: %v %s", args, err, out)
	}
}

func TestScanAndGitEvolution(t *testing.T) {
	repo := t.TempDir()
	writeFile(t, filepath.Join(repo, "agents-home/skills/alpha/SKILL.md"), "alpha v1\n")
	writeFile(t, filepath.Join(repo, "claude/skills/beta/SKILL.md"), "beta v1\n")
	git(t, repo, "init", "-q")
	git(t, repo, "add", "-A")
	git(t, repo, "commit", "-q", "-m", "initial skills")
	writeFile(t, filepath.Join(repo, "agents-home/skills/gamma/SKILL.md"), "gamma v1\n")
	writeFile(t, filepath.Join(repo, "agents-home/skills/alpha/SKILL.md"), "alpha v2\n")
	git(t, repo, "add", "-A")
	git(t, repo, "commit", "-q", "-m", "evolve skills")

	skills := scanSkills(repo)
	if len(skills) != 3 {
		t.Fatalf("expected 3 skills, got %d: %+v", len(skills), skills)
	}
	events := gitChanges(repo, 30)
	if len(events) < 3 {
		t.Fatalf("expected git events for added and changed skills, got %+v", events)
	}
	foundAdded := false
	foundChanged := false
	for _, e := range events {
		if e.Skill == "gamma" && e.Status == "A" {
			foundAdded = true
		}
		if e.Skill == "alpha" && e.Status == "M" {
			foundChanged = true
		}
	}
	if !foundAdded || !foundChanged {
		t.Fatalf("missing expected events: %+v", events)
	}
}

func TestSnapshotDiff(t *testing.T) {
	repo := t.TempDir()
	state := t.TempDir()
	t.Setenv("PORTABLE_STATE_DIR", state)
	writeFile(t, filepath.Join(repo, "agents-home/skills/alpha/SKILL.md"), "alpha v1\n")
	rep, _ := buildReport(repo, 30, true)
	if len(rep.Local.Added) != 0 {
		t.Fatalf("first run should have no local diff: %+v", rep.Local)
	}
	writeFile(t, filepath.Join(repo, "agents-home/skills/beta/SKILL.md"), "beta v1\n")
	writeFile(t, filepath.Join(repo, "agents-home/skills/alpha/SKILL.md"), "alpha v2\n")
	rep, _ = buildReport(repo, 30, false)
	if len(rep.Local.Added) != 1 || len(rep.Local.Changed) != 1 {
		t.Fatalf("expected 1 added and 1 changed, got %+v", rep.Local)
	}
}

func TestSparkline(t *testing.T) {
	if got := sparkline(map[string]int{}, 7); got != "·······" {
		t.Fatalf("empty sparkline = %q", got)
	}
	got := sparkline(map[string]int{"2026-12-20": 3}, 28)
	if len([]rune(got)) != 28 {
		t.Fatalf("sparkline length = %d", len([]rune(got)))
	}
}
