#!/usr/bin/env bash
# Disable every user-scope MCP server for one project before claude starts.
# Usage: disable-all-mcp.sh [project-path]   (default: current directory)
# Enable one for the session with /mcp. The next launch disables all again.
# Project .mcp.json servers are not covered (they need disabledMcpjsonServers).
set -euo pipefail

f="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/.claude.json"   # Claude Code reads this file, not ~/.claude.json, when CLAUDE_CONFIG_DIR is set
[ -f "$f" ] || exit 0

tmp="$(mktemp "$f.XXXXXX")"   # same directory, so mv is atomic; mode 600
trap 'rm -f "$tmp"' EXIT
jq --arg p "${1:-$PWD}" \
  '.projects[$p].disabledMcpServers = (.mcpServers // {} | keys)' "$f" > "$tmp"
mv "$tmp" "$f"
