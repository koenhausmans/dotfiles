#!/usr/bin/env bash
set -euo pipefail

BASEDIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "$BASEDIR/../lib/links.sh"

config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
pi_agent_dir="${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}"
omp_agent_dir="${PI_CODING_AGENT_DIR:-$HOME/.omp/agent}"
mkdir -p -- "$config_home/bat" "$config_home/rumdl" "$config_home/opencode" \
    "$pi_agent_dir/extensions" "$omp_agent_dir"
link_files \
    "$BASEDIR/bat/config" "$config_home/bat/config" \
    "$BASEDIR/rumdl/rumdl.toml" "$config_home/rumdl/rumdl.toml" \
    "$BASEDIR/opencode/AGENTS.md" "$config_home/opencode/AGENTS.md" \
    "$BASEDIR/pi/plan-mode/index.ts" "$pi_agent_dir/extensions/plan-mode.ts" \
    "$BASEDIR/pi/parallel-web.ts" "$pi_agent_dir/extensions/parallel-web.ts"

# Use the existing JSON format when JSONC is absent, rather than adding a second config.
config="$config_home/opencode/opencode.jsonc"
if [[ ! -e $config && ! -L $config ]] &&
    [[ -e $config_home/opencode/opencode.json || -L $config_home/opencode/opencode.json ]]; then
    config="$config_home/opencode/opencode.json"
fi

omp_config="$omp_agent_dir/config.yml"
if [[ ! -e $omp_config && ! -L $omp_config ]] &&
    [[ -e $omp_agent_dir/config.yaml || -L $omp_agent_dir/config.yaml ]]; then
    omp_config="$omp_agent_dir/config.yaml"
fi

copy_files \
    "$BASEDIR/opencode/opencode.jsonc" "$config" \
    "$BASEDIR/opencode/cli.json" "$config_home/opencode/cli.json" \
    "$BASEDIR/pi/keybindings.json" "$pi_agent_dir/keybindings.json" \
    "$BASEDIR/omp/config.yml" "$omp_config"
