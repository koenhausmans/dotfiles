#!/usr/bin/env bash
set -euo pipefail

BASEDIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "$BASEDIR/../../lib/links.sh"

mkdir -p -- "$HOME/.gemini/config" "$HOME/.gemini/antigravity-cli"
link_files "$BASEDIR/AGENTS.md" "$HOME/.gemini/config/AGENTS.md"
copy_files "$BASEDIR/settings.json" "$HOME/.gemini/antigravity-cli/settings.json"
