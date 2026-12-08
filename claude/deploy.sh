#!/bin/bash
# Link Claude Code config from this topic into ~/.claude and merge MCP servers.
set -e

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLAUDE_HOME="$HOME/.claude"

mkdir -p "$CLAUDE_HOME/skills"

ln -sf "$REPO_DIR/AGENTS.md" "$CLAUDE_HOME/CLAUDE.md"
ln -sf "$REPO_DIR/settings.json" "$CLAUDE_HOME/settings.json"

# Merge mcpServers from .claude.json and mcp.json in this topic by server name,
# then replace mcpServers in the active Claude config file with the merged list.
# The active file is $CLAUDE_CONFIG_DIR/.claude.json when that variable is set,
# otherwise ~/.claude.json. On a name clash, the mcp.json entry wins.
CLAUDE_JSON="${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json"
if [ -f "$CLAUDE_JSON" ]; then
    cp "$CLAUDE_JSON" "$CLAUDE_JSON.backup"
    jq -s '.[0] + {mcpServers: ((.[1].mcpServers // {}) + (.[2].mcpServers // {}))}' "$CLAUDE_JSON" "$REPO_DIR/.claude.json" "$REPO_DIR/mcp.json" > "$CLAUDE_JSON.tmp"
    mv "$CLAUDE_JSON.tmp" "$CLAUDE_JSON"
    echo "  Merged .claude.json and mcp.json into mcpServers in $CLAUDE_JSON"
else
    echo "  Warning: $CLAUDE_JSON not found, skipping MCP merge"
fi

# Drop broken skill symlinks and any left over from the old claudie repo
find "$CLAUDE_HOME/skills" -maxdepth 1 -type l \( ! -exec test -e {} \; -o -lname "$HOME/code/claudie/*" \) -delete

for skill in "$REPO_DIR/skills"/*/; do
    ln -sfn "${skill%/}" "$CLAUDE_HOME/skills/$(basename "$skill")"
    echo "  Linked skill: $(basename "$skill")"
done
