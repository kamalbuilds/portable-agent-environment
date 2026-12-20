package main

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"flag"
	"fmt"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"syscall"
	"time"
)

type Skill struct {
	Name   string `json:"name"`
	Source string `json:"source"`
	Hash   string `json:"hash"`
}

type Change struct {
	Date   string `json:"date"`
	Status string `json:"status"`
	Skill  string `json:"skill"`
	Source string `json:"source"`
	Commit string `json:"commit,omitempty"`
}

type Snapshot struct {
	Time   string  `json:"time"`
	Skills []Skill `json:"skills"`
}

type Diff struct {
	Added   []string `json:"added"`
	Changed []string `json:"changed"`
	Removed []string `json:"removed"`
}

type Report struct {
	Repo         string         `json:"repo"`
	Time         string         `json:"time"`
	Shared       int            `json:"shared"`
	Claude       int            `json:"claude"`
	Total        int            `json:"total"`
	Added        int            `json:"added"`
	Changed      int            `json:"changed"`
	Removed      int            `json:"removed"`
	ByDay        map[string]int `json:"by_day"`
	Events       []Change       `json:"events"`
	Local        Diff           `json:"local"`
	LastSnapshot string         `json:"last_snapshot,omitempty"`
}

var skillRoots = []struct {
	Rel    string
	Source string
}{
	{"agents-home/skills", "shared"},
	{"claude/skills", "claude"},
	{"skills", "shared"},
}

func skillRootList(repo string) []struct {
	Rel    string
	Source string
} {
	var out []struct {
		Rel    string
		Source string
	}
	for _, r := range skillRoots {
		if _, err := os.Stat(filepath.Join(repo, r.Rel)); err == nil {
			out = append(out, r)
		}
	}
	return out
}

func fileHash(path string) string {
	data, err := os.ReadFile(path)
	if err != nil {
		return ""
	}
	sum := sha256.Sum256(data)
	return hex.EncodeToString(sum[:])[:16]
}

func skillHash(dir string) string {
	entries, err := os.ReadDir(dir)
	if err != nil {
		return ""
	}
	var names []string
	for _, e := range entries {
		names = append(names, e.Name())
	}
	sort.Strings(names)
	h := sha256.New()
	h.Write([]byte(strings.Join(names, "\n")))
	for _, name := range names {
		h.Write([]byte("\n" + name + ":" + fileHash(filepath.Join(dir, name))))
	}
	return hex.EncodeToString(h.Sum(nil))[:16]
}

func scanSkills(repo string) []Skill {
	var skills []Skill
	for _, root := range skillRootList(repo) {
		base := filepath.Join(repo, root.Rel)
		entries, err := os.ReadDir(base)
		if err != nil {
			continue
		}
		for _, e := range entries {
			if !e.IsDir() {
				continue
			}
			name := e.Name()
			if strings.HasPrefix(name, ".") {
				continue
			}
			dir := filepath.Join(base, name)
			if _, err := os.Stat(filepath.Join(dir, "SKILL.md")); err != nil {
				if _, err2 := os.Stat(dir); err2 != nil {
					continue
				}
			}
			skills = append(skills, Skill{Name: name, Source: root.Source, Hash: skillHash(dir)})
		}
	}
	sort.Slice(skills, func(i, j int) bool {
		if skills[i].Source == skills[j].Source {
			return skills[i].Name < skills[j].Name
		}
		return skills[i].Source < skills[j].Source
	})
	return skills
}

func gitChanges(repo string, days int) []Change {
	since := fmt.Sprintf("--since=%d.days.ago", days)
	cmd := exec.Command("git", "-C", repo, "log", since, "--name-status", "--format=@@%ct|%h|%s", "--", "agents-home/skills", "claude/skills", "skills")
	out, err := cmd.Output()
	if err != nil {
		return nil
	}
	var changes []Change
	date, commit := "", ""
	seen := map[string]bool{}
	for _, line := range strings.Split(string(out), "\n") {
		line = strings.TrimSpace(line)
		if line == "" {
			continue
		}
		if strings.HasPrefix(line, "@@") {
			parts := strings.Split(strings.TrimPrefix(line, "@@"), "|")
			if len(parts) >= 2 {
				ts, _ := strconv.ParseInt(parts[0], 10, 64)
				date = time.Unix(ts, 0).UTC().Format("2006-01-02")
				commit = parts[1]
			}
			continue
		}
		fields := strings.Fields(line)
		if len(fields) < 2 {
			continue
		}
		status := fields[0]
		path := fields[len(fields)-1]
		if status == "R100" || status == "R" {
			path = fields[len(fields)-1]
		}
		source, skill := skillFromPath(path)
		if skill == "" || source == "" {
			continue
		}
		key := date + "|" + status + "|" + source + "|" + skill
		if seen[key] {
			continue
		}
		seen[key] = true
		changes = append(changes, Change{Date: date, Status: status, Skill: skill, Source: source, Commit: commit})
	}
	sort.Slice(changes, func(i, j int) bool {
		if changes[i].Date == changes[j].Date {
			return changes[i].Skill < changes[j].Skill
		}
		return changes[i].Date > changes[j].Date
	})
	return changes
}

func skillFromPath(path string) (string, string) {
	parts := strings.Split(filepath.ToSlash(path), "/")
	for _, r := range skillRoots {
		rootParts := strings.Split(r.Rel, "/")
		if len(parts) > len(rootParts) {
			match := true
			for i, p := range rootParts {
				if parts[i] != p {
					match = false
					break
				}
			}
			if match && len(parts) > len(rootParts) {
				return r.Source, parts[len(rootParts)]
			}
		}
	}
	return "", ""
}

func diffSkills(prev []Skill, cur []Skill) Diff {
	prevMap := map[string]Skill{}
	for _, s := range prev {
		prevMap[s.Source+"/"+s.Name] = s
	}
	curMap := map[string]Skill{}
	for _, s := range cur {
		curMap[s.Source+"/"+s.Name] = s
	}
	var d Diff
	for k, c := range curMap {
		p, ok := prevMap[k]
		if !ok {
			d.Added = append(d.Added, k)
		} else if p.Hash != c.Hash {
			d.Changed = append(d.Changed, k)
		}
	}
	for k := range prevMap {
		if _, ok := curMap[k]; !ok {
			d.Removed = append(d.Removed, k)
		}
	}
	sort.Strings(d.Added)
	sort.Strings(d.Changed)
	sort.Strings(d.Removed)
	return d
}

func stateDir() string {
	if v := os.Getenv("PORTABLE_STATE_DIR"); v != "" {
		return v
	}
	home, _ := os.UserHomeDir()
	return filepath.Join(home, ".portable-agent-state")
}

func snapshotDir() string {
	return filepath.Join(stateDir(), "skillwatch")
}

func latestSnapshot() (Snapshot, string) {
	dir := snapshotDir()
	entries, err := os.ReadDir(dir)
	if err != nil {
		return Snapshot{}, ""
	}
	var files []string
	for _, e := range entries {
		if !e.IsDir() && strings.HasSuffix(e.Name(), ".json") {
			files = append(files, e.Name())
		}
	}
	if len(files) == 0 {
		return Snapshot{}, ""
	}
	sort.Strings(files)
	path := filepath.Join(dir, files[len(files)-1])
	data, err := os.ReadFile(path)
	if err != nil {
		return Snapshot{}, ""
	}
	var s Snapshot
	if json.Unmarshal(data, &s) != nil {
		return Snapshot{}, ""
	}
	return s, path
}

func saveSnapshot(skills []Skill) (string, error) {
	dir := snapshotDir()
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return "", err
	}
	path := filepath.Join(dir, time.Now().UTC().Format("20060102T150405.000Z")+".json")
	s := Snapshot{Time: time.Now().UTC().Format(time.RFC3339), Skills: skills}
	data, err := json.MarshalIndent(s, "", "  ")
	if err != nil {
		return "", err
	}
	if err := os.WriteFile(path, data, 0o600); err != nil {
		return "", err
	}
	return path, nil
}

func buildReport(repo string, days int, record bool) (Report, []Skill) {
	skills := scanSkills(repo)
	rep := Report{Repo: repo, Time: time.Now().Format("2006-01-02 15:04:05"), ByDay: map[string]int{}}
	for _, s := range skills {
		if s.Source == "shared" {
			rep.Shared++
		} else if s.Source == "claude" {
			rep.Claude++
		}
	}
	rep.Total = len(skills)
	prev, prevPath := latestSnapshot()
	if prevPath != "" {
		rep.LastSnapshot = prevPath
		rep.Local = diffSkills(prev.Skills, skills)
	}
	events := gitChanges(repo, days)
	for _, e := range events {
		rep.ByDay[e.Date]++
		switch e.Status {
		case "A":
			rep.Added++
		case "D":
			rep.Removed++
		default:
			rep.Changed++
		}
	}
	if len(events) > 40 {
		events = events[:40]
	}
	rep.Events = events
	if record {
		_, _ = saveSnapshot(skills)
	}
	return rep, skills
}

func sparkline(byDay map[string]int, days int) string {
	now := time.Now().UTC()
	blocks := []rune("▁▂▃▄▅▆▇█")
	max := 0
	vals := make([]int, days)
	for i := 0; i < days; i++ {
		d := now.AddDate(0, 0, -(days - 1 - i)).Format("2006-01-02")
		vals[i] = byDay[d]
		if vals[i] > max {
			max = vals[i]
		}
	}
	if max == 0 {
		return strings.Repeat("·", days)
	}
	var b strings.Builder
	for _, v := range vals {
		idx := 0
		if max > 0 {
			idx = int(float64(v) / float64(max) * float64(len(blocks)-1))
		}
		if v == 0 {
			b.WriteRune('·')
		} else {
			b.WriteRune(blocks[idx])
		}
	}
	return b.String()
}

func render(rep Report, days int, limit int, color bool) string {
	cyan, green, yellow, red, dim, reset := "", "", "", "", "", ""
	if color {
		cyan, green, yellow, red, dim, reset = "\033[36m", "\033[32m", "\033[33m", "\033[31m", "\033[2m", "\033[0m"
	}
	var b strings.Builder
	fmt.Fprintf(&b, "%sskillwatch%s  %s%s%s\n", cyan, reset, dim, rep.Time, reset)
	fmt.Fprintf(&b, "repo: %s\n", rep.Repo)
	fmt.Fprintf(&b, "skills: %s%d shared%s + %s%d claude%s = %d\n", green, rep.Shared, reset, yellow, rep.Claude, reset, rep.Total)
	fmt.Fprintf(&b, "evolution (%dd): %s+%d added%s  %s~%d updated%s  %s-%d removed%s\n", days, green, rep.Added, reset, yellow, rep.Changed, reset, red, rep.Removed, reset)
	fmt.Fprintf(&b, "activity: %s\n", sparkline(rep.ByDay, min(days, 28)))
	if rep.LastSnapshot != "" {
		fmt.Fprintf(&b, "local since last snapshot: %s+%d%s %s~%d%s %s-%d%s\n", green, len(rep.Local.Added), reset, yellow, len(rep.Local.Changed), reset, red, len(rep.Local.Removed), reset)
		if len(rep.Local.Added) > 0 {
			fmt.Fprintf(&b, "  new: %s\n", strings.Join(rep.Local.Added, ", "))
		}
		if len(rep.Local.Changed) > 0 {
			fmt.Fprintf(&b, "  changed: %s\n", strings.Join(rep.Local.Changed, ", "))
		}
		if len(rep.Local.Removed) > 0 {
			fmt.Fprintf(&b, "  removed: %s\n", strings.Join(rep.Local.Removed, ", "))
		}
	}
	if len(rep.Events) > 0 {
		fmt.Fprintf(&b, "recent changes:\n")
		n := min(limit, len(rep.Events))
		for _, e := range rep.Events[:n] {
			label := "~"
			if e.Status == "A" {
				label = "+"
			} else if e.Status == "D" {
				label = "-"
			}
			fmt.Fprintf(&b, "  %s %s %-9s %s%s%s (%s)\n", e.Date, label, e.Source, dim, e.Skill, reset, e.Commit)
		}
	}
	return b.String()
}

func min(a, b int) int {
	if a < b {
		return a
	}
	return b
}

func main() {
	repo := flag.String("repo", "", "agent-config repo path")
	days := flag.Int("days", 30, "git history window in days")
	limit := flag.Int("limit", 12, "recent events to print")
	watch := flag.Bool("watch", false, "live refresh")
	interval := flag.Duration("interval", 2*time.Second, "watch interval")
	jsonOut := flag.Bool("json", false, "JSON output")
	noColor := flag.Bool("no-color", false, "disable ANSI colors")
	record := flag.Bool("record", true, "save a local skill snapshot")
	flag.Parse()

	if *repo == "" {
		home, _ := os.UserHomeDir()
		candidate := filepath.Join(home, "agent-config")
		if _, err := os.Stat(candidate); err == nil {
			*repo = candidate
		} else {
			cwd, _ := os.Getwd()
			*repo = cwd
		}
	}
	color := !*noColor && os.Getenv("NO_COLOR") == "" && !*jsonOut
	if *watch {
		stop := make(chan os.Signal, 1)
		signal.Notify(stop, os.Interrupt, syscall.SIGTERM)
		prev := map[string]Skill{}
		first := true
		for {
			rep, skills := buildReport(*repo, *days, false)
			if !first {
				cur := map[string]Skill{}
				for _, s := range skills {
					cur[s.Source+"/"+s.Name] = s
				}
				var live []string
				for k, s := range cur {
					if p, ok := prev[k]; !ok {
						live = append(live, "+"+k)
					} else if p.Hash != s.Hash {
						live = append(live, "~"+k)
					}
				}
				for k := range prev {
					if _, ok := cur[k]; !ok {
						live = append(live, "-"+k)
					}
				}
				sort.Strings(live)
				rep.Local = Diff{}
				if len(live) > 0 {
					rep.Events = append([]Change{{Date: time.Now().Format("15:04:05"), Status: "M", Skill: strings.Join(live, " "), Source: "live"}}, rep.Events...)
				}
			}
			prev = map[string]Skill{}
			for _, s := range skills {
				prev[s.Source+"/"+s.Name] = s
			}
			first = false
			if *jsonOut {
				data, _ := json.MarshalIndent(rep, "", "  ")
				fmt.Println(string(data))
			} else {
				fmt.Print("\033[H\033[2J")
				fmt.Print(render(rep, *days, *limit, color))
				fmt.Printf("%swatching every %s, Ctrl-C to stop%s\n", "\033[2m", *interval, "\033[0m")
			}
			select {
			case <-stop:
				return
			case <-time.After(*interval):
			}
		}
	}
	rep, _ := buildReport(*repo, *days, *record)
	if *jsonOut {
		data, _ := json.MarshalIndent(rep, "", "  ")
		fmt.Println(string(data))
		return
	}
	fmt.Print(render(rep, *days, *limit, color))
}
