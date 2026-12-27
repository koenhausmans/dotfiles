#!/usr/bin/env bash
set -euo pipefail

BASEDIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$BASEDIR/../lib/links.sh"

opencode="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
pi="${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}"
omp="${PI_CODING_AGENT_DIR:-$HOME/.omp/agent}"
for name in caveman ponytail; do
    file="$HOME/.agents/instructions/$name.instructions.md"
    [[ -r $file ]] || info 'Missing shared instruction: %s (set up ~/.agents from ai-boilerplate)' "$file"
done
mkdir -p -- "$opencode" "$pi/extensions" "$omp/extensions"
link_files \
    "$BASEDIR/AGENTS.md" "$opencode/AGENTS.md" \
    "$BASEDIR/AGENTS.md" "$pi/AGENTS.md" \
    "$BASEDIR/pi/plan-mode/index.ts" "$pi/extensions/plan-mode.ts" \
    "$BASEDIR/pi/effort.ts" "$pi/extensions/effort.ts" \
    "$BASEDIR/pi/parallel-web.ts" "$pi/extensions/parallel-web.ts" \
    "$BASEDIR/pi/subagent.ts" "$pi/extensions/subagent.ts" \
    "$BASEDIR/omp/plan-badge.ts" "$omp/extensions/plan-badge.ts"
if [[ $omp != "$pi" ]]; then
    link_files "$BASEDIR/AGENTS.md" "$omp/AGENTS.md"
fi

# Model configs hold this machine's choices: install once, never overwrite.
copy_default() {
    local src=$1 dst=$2
    if [[ ! -e $dst && ! -L $dst ]]; then
        copy_files "$src" "$dst"
    elif ! cmp -s -- "$src" "$dst"; then
        info 'Keeping %s. Compare: diff %q %q' "$dst" "$dst" "$src"
    fi
}

for name in settings.json plan-mode.json; do
    copy_default "$BASEDIR/pi/$name" "$pi/$name"
done
if [[ -f $pi/settings.json ]] && ! grep -q '"defaultModel"' "$pi/settings.json"; then
    info 'No default model in %s; see %s' "$pi/settings.json" "$BASEDIR/pi/settings.json"
fi

config="$opencode/opencode.jsonc"
if [[ ! -e $config && ! -L $config ]] && [[ -e $opencode/opencode.json || -L $opencode/opencode.json ]]; then
    config="$opencode/opencode.json"
fi
omp_config="$omp/config.yml"
if [[ ! -e $omp_config && ! -L $omp_config ]] && [[ -e $omp/config.yaml || -L $omp/config.yaml ]]; then
    omp_config="$omp/config.yaml"
fi
copy_files \
    "$BASEDIR/opencode/opencode.jsonc" "$config" \
    "$BASEDIR/opencode/cli.json" "$opencode/cli.json" \
    "$BASEDIR/pi/keybindings.json" "$pi/keybindings.json"
copy_default "$BASEDIR/omp/config.yml" "$omp_config"

omp_keybindings="$omp/keybindings.yml"
if [[ ! -e $omp_keybindings && ! -L $omp_keybindings ]]; then
    if [[ -e $omp/keybindings.yaml || -L $omp/keybindings.yaml ]]; then
        omp_keybindings="$omp/keybindings.yaml"
    elif [[ $omp != "$pi" && ( -e $omp/keybindings.json || -L $omp/keybindings.json ) ]]; then
        info 'Keeping %s. Run OMP once to migrate it, then rerun this installer.' "$omp/keybindings.json"
        exit 0
    fi
fi
copy_files "$BASEDIR/omp/keybindings.yml" "$omp_keybindings"
