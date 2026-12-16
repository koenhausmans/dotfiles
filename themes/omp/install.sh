#!/usr/bin/env bash
set -euo pipefail

BASEDIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
themes_dir="${PI_CODING_AGENT_DIR:-$HOME/.omp/agent}/themes"

source "$BASEDIR/../../lib/links.sh"

if ! command -v omp > /dev/null; then
    info 'omp is not installed, skipping its themes'
    exit 0
fi

links=()
for theme in "$BASEDIR"/*.json; do
    links+=("$theme" "$themes_dir/${theme##*/}")
done

mkdir -p "$themes_dir"
link_files "${links[@]}"
