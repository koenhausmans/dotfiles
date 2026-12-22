#!/usr/bin/env bash
set -euo pipefail

BASEDIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "$BASEDIR/../lib/helpers.sh"

if [[ -n ${PI_CODING_AGENT_DIR:-} ]] && command -v pi > /dev/null && command -v omp > /dev/null; then
    fail 'Pi and OMP themes need separate agent directories. Unset PI_CODING_AGENT_DIR or run each theme installer with a distinct value.'
fi

# Each installer checks whether its tool is installed and skips it otherwise.
for tool in claude-code opencode pi omp; do
    info "Installing \e[1mthemes/$tool\e[0m"
    "$BASEDIR/$tool/install.sh" || fail "Error while installing \e[1mthemes/$tool\e[0m"
done
