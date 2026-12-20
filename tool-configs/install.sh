#!/usr/bin/env bash
set -euo pipefail

BASEDIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$BASEDIR/../lib/links.sh"

config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
mkdir -p -- "$config_home/bat" "$config_home/rumdl"
link_files \
    "$BASEDIR/bat/config" "$config_home/bat/config" \
    "$BASEDIR/rumdl/rumdl.toml" "$config_home/rumdl/rumdl.toml"
