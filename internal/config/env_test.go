package config

import (
	"bufio"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"testing"
)

var getenvLiteralRE = regexp.MustCompile(`os\.Getenv\("([A-Z][A-Z0-9_]*)"\)`)

// TestEnvExampleCovers asserts that every env key referenced via os.Getenv
// anywhere under internal/ is documented in .env.example. This is the
// "no surprise env vars" guard — if a developer adds os.Getenv("FOO") and
// forgets to update .env.example, this test fails.
func TestEnvExampleCovers(t *testing.T) {
	repoRoot := findRepoRoot(t)

	documented := loadEnvExampleKeys(t, filepath.Join(repoRoot, ".env.example"))

	consumed := map[string]string{} // key -> first file:line that referenced it
	err := filepath.Walk(filepath.Join(repoRoot, "internal"), func(path string, info os.FileInfo, err error) error {
		if err != nil {
			return err
		}
		if info.IsDir() || !strings.HasSuffix(path, ".go") || strings.HasSuffix(path, "_test.go") {
			return nil
		}
		data, err := os.ReadFile(path) //nolint:gosec // test walks repo-rooted internal/ tree
		if err != nil {
			return err
		}
		for lineno, line := range strings.Split(string(data), "\n") {
			for _, m := range getenvLiteralRE.FindAllStringSubmatch(line, -1) {
				if _, seen := consumed[m[1]]; !seen {
					consumed[m[1]] = filepath.ToSlash(path) + ":" + itoa(lineno+1)
				}
			}
		}
		return nil
	})
	if err != nil {
		t.Fatalf("walk internal/: %v", err)
	}

	for key, where := range consumed {
		if _, ok := documented[key]; !ok {
			t.Errorf("env key %q referenced at %s is missing from .env.example", key, where)
		}
	}
}

func loadEnvExampleKeys(t *testing.T, path string) map[string]struct{} {
	t.Helper()
	f, err := os.Open(path) //nolint:gosec // test reads repo-rooted .env.example
	if err != nil {
		t.Fatalf("open %s: %v", path, err)
	}
	defer func() { _ = f.Close() }()
	keys := map[string]struct{}{}
	s := bufio.NewScanner(f)
	for s.Scan() {
		line := strings.TrimSpace(s.Text())
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		if i := strings.IndexByte(line, '='); i > 0 {
			keys[line[:i]] = struct{}{}
		}
	}
	return keys
}

func findRepoRoot(t *testing.T) string {
	t.Helper()
	wd, err := os.Getwd()
	if err != nil {
		t.Fatalf("getwd: %v", err)
	}
	for d := wd; d != "/" && d != "."; d = filepath.Dir(d) {
		if _, err := os.Stat(filepath.Join(d, "go.mod")); err == nil {
			return d
		}
	}
	t.Fatal("could not locate go.mod walking up from " + wd)
	return ""
}

func itoa(n int) string {
	// small int-to-string to avoid importing strconv just for line numbers
	if n == 0 {
		return "0"
	}
	sign := ""
	if n < 0 {
		sign = "-"
		n = -n
	}
	var buf [20]byte
	i := len(buf)
	for n > 0 {
		i--
		buf[i] = byte('0' + n%10)
		n /= 10
	}
	return sign + string(buf[i:])
}
