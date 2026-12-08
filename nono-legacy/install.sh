#!/bin/sh

# Install nono
# https://github.com/nolabs-ai/nono
command -v nono >/dev/null || brew install nono

# Agent packs (provide base profiles, e.g. `claude-code`)
nono pull nolabs-ai/claude
nono pull nolabs-ai/opencode

# Keychain-free copy of the claude pack profile (re-run after `nono update`)
"$HOME/.dotfiles/nono-legacy/claude-nokeychain.sh"

# Symlink profiles and config into nono config directory
ln -sfn "$HOME/.dotfiles/nono-legacy/profiles" "$HOME/.config/nono/profiles"
ln -sf "$HOME/.dotfiles/nono-legacy/config.toml" "$HOME/.config/nono/config.toml"

# Update nono profile json schema to the latest version
nono profile schema > "$HOME/.dotfiles/nono-legacy/profile.schema.json"
