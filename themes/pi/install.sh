#!/usr/bin/env bash
set -euo pipefail

BASEDIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
themes_dir="${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}/themes"

source "$BASEDIR/../../lib/links.sh"

if ! command -v pi > /dev/null; then
    info 'Pi is not installed, skipping its theme'
    exit 0
fi

mkdir -p -- "$themes_dir"
link_files "$BASEDIR/kanagawa-wave.json" "$themes_dir/kanagawa-wave.json"
