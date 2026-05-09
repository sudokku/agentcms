package config

import (
	"encoding/json"
	"os"
	"path/filepath"
	"testing"
)

type mcpFile struct {
	McpServers map[string]any `json:"mcpServers"`
}

// TestMcpJsonShape locks the three required MCP servers (Context7, gopls,
// godoc-mcp) so accidental edits to .mcp.json fail the test suite — INFRA-06.
func TestMcpJsonShape(t *testing.T) {
	repoRoot := findRepoRoot(t)
	path := filepath.Join(repoRoot, ".mcp.json")
	data, err := os.ReadFile(path) //nolint:gosec // test reads repo-rooted .mcp.json
	if err != nil {
		t.Fatalf("read %s: %v", path, err)
	}

	var m mcpFile
	if err := json.Unmarshal(data, &m); err != nil {
		t.Fatalf("parse %s: %v", path, err)
	}

	for _, want := range []string{"context7", "gopls", "godoc-mcp"} {
		if _, ok := m.McpServers[want]; !ok {
			t.Errorf(".mcp.json mcpServers missing required key %q", want)
		}
	}
}
