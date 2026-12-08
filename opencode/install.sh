#!/bin/sh
#
# Install OpenCode. The nono pack (nolabs-ai/opencode) is pulled by nono-legacy/install.sh. The nono/ install does not pull it yet (see nono/TODO.md).
# https://opencode.ai
command -v opencode >/dev/null || brew install opencode
