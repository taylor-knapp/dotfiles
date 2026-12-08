#!/bin/sh

# Copy nono/ into the uaa-shared repo. Each excluded file is also removed from the destination.
# Usage: sync-nono [-n]
#   -n  Print the changes without making them.
# NONO_SYNC_DEST overrides the destination. Use it to test the script.

set -eu

SRC="$(cd "$(dirname "$0")" && pwd)"
DEST="${NONO_SYNC_DEST:-$HOME/code/ct/uaa-shared/taylor.knapp/nono}"

DRY_RUN=""
if [ "${1:-}" = "-n" ]; then
  DRY_RUN=1
fi

if [ ! -d "$(dirname "$DEST")" ]; then
  echo "sync-nono: $(dirname "$DEST") not found. Clone uaa-shared first." >&2
  exit 1
fi
mkdir -p "$DEST"

# Excluded files are not copied.
# Keep this list in sync with the layout in README.md.
rsync -av --delete ${DRY_RUN:+-n} \
  --exclude '.env' \
  --exclude 'personal-init.sh' \
  --exclude 'profiles/personal.jsonc' \
  --exclude 'profiles/nolabs-ai-claude.jsonc' \
  --exclude 'alias.zsh' \
  --exclude 'path.zsh' \
  --exclude 'TODO.md' \
  --exclude 'sync-nono.sh' \
  "$SRC/" "$DEST/"

echo "sync-nono: done. Destination: $DEST"
