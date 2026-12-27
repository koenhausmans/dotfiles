# shellcheck shell=bash
# Model setup for Pi and OMP, sourced by install.sh. Profiles live in models.json.
# Model configs hold this machine's choices: create once, never overwrite.

known_providers=(github-copilot anthropic)
mise="$HOME/.local/bin/mise"

# Tools installed by mise may not be on PATH yet.
have_tool() {
    command -v "$1" > /dev/null || "$mise" which "$1" > /dev/null 2>&1
}

run_tool() {
    if command -v "$1" > /dev/null; then
        "$@"
    else
        "$mise" exec -- "$@"
    fi
}

pi_providers() {
    have_tool pi || return 0
    run_tool pi --no-extensions --list-models < /dev/null 2> /dev/null |
        awk 'NF == 6 && $1 != "provider" { print $1 }' | sort -u || true
}

omp_providers() {
    have_tool omp || return 0
    run_tool omp models --no-extensions --json < /dev/null 2> /dev/null |
        run_tool jq -r '.models[].provider' 2> /dev/null | sort -u || true
}

detected_profiles() {
    local name
    for name in "${known_providers[@]}"; do
        if grep -qx -- "$name" <<< "$1"; then
            printf '%s\n' "$name"
        fi
    done
}

# Set $profile from the only detected provider, or ask. Empty means no models.
choose_profile() {
    local tool=$1 reply
    profile=$(detected_profiles "$2")
    [[ $profile == *$'\n'* || -z $profile ]] || return 0
    profile=''
    ( : < /dev/tty ) 2> /dev/null || return 0
    while :; do
        user 'Models for %s: [c] github-copilot, [a] anthropic, [s]kip?' "$tool" > /dev/tty
        IFS= read -r reply < /dev/tty || return 0
        case $reply in
            c) profile=github-copilot; return 0 ;;
            a) profile=anthropic; return 0 ;;
            s) return 0 ;;
        esac
    done
}

# profile_config <pi-settings|pi-plan|omp> <provider>
profile_config() {
    local filter
    case $1 in
        pi-settings) filter='.[$p].default | {defaultProvider: $p, defaultModel: .model, defaultThinkingLevel: .thinking}' ;;
        pi-plan) filter='.[$p].plan | {provider: $p, model: .model, thinkingLevel: .thinking}' ;;
        omp) filter='"modelRoles:", (.[$p] | to_entries[] | "  \(.key): \($p)/\(.value.model):\(.value.thinking)")' ;;
    esac
    run_tool jq -r --arg p "$2" "$filter" "$BASEDIR/models.json"
}

suggest_models() {
    local kind=$1 name
    name=$(detected_profiles "$2" | head -n 1)
    if [[ -n $name ]]; then
        info 'To use %s, set:' "$name"
        profile_config "$kind" "$name"
    fi
}

# check_provider <kind> <file> <configured provider> <available providers>
check_provider() {
    if [[ -n $3 && -n $4 ]] && ! grep -qx -- "$3" <<< "$4"; then
        info 'Provider %s in %s is not available.' "$3" "$2"
        suggest_models "$1" "$4"
    fi
}

# Settings other than models, to tell whether a config differs from the starter.
shared_json() {
    run_tool jq -S 'del(.defaultProvider, .defaultModel, .defaultThinkingLevel, .lastChangelogVersion)' \
        "$1" 2> /dev/null || cat -- "$1"
}

shared_yaml() {
    awk '/^[^ #]/ { roles = /^modelRoles:/ } !roles' "$1"
}

keeping() {
    local compare=diff
    if command -v nvim > /dev/null; then
        compare='nvim -d'
    elif command -v vim > /dev/null; then
        compare='vim -d'
    fi
    info 'Keeping %s. Compare: %s %q %q' "$1" "$compare" "$1" "$2"
}

setup_pi_models() {
    local settings=$1/settings.json plan=$1/plan-mode.json starter=$BASEDIR/pi/settings.json
    local providers='' profile='' content provider
    local new_settings=false new_plan=false
    [[ -e $settings || -L $settings ]] || new_settings=true
    [[ -e $plan || -L $plan ]] || new_plan=true

    if have_tool jq; then
        providers=$(pi_providers)
        if [[ $new_settings == true || $new_plan == true ]]; then
            choose_profile Pi "$providers"
        fi
    else
        info 'jq not found: installing Pi configs without models'
    fi

    if [[ $new_settings == true && -n $profile ]]; then
        content=$(profile_config pi-settings "$profile" |
            run_tool jq -s '.[1] + .[0]' - "$starter")
        printf '%s\n' "$content" > "$settings"
        success 'Created: %s (%s models)' "$settings" "$profile"
    elif [[ $new_settings == true ]]; then
        copy_files "$starter" "$settings"
    elif [[ -f $settings ]]; then
        if [[ $(shared_json "$settings") != "$(shared_json "$starter")" ]]; then
            keeping "$settings" "$starter"
        fi
        if ! grep -q '"defaultModel"' "$settings"; then
            info 'No default model in %s' "$settings"
            suggest_models pi-settings "$providers"
        fi
    fi

    if [[ $new_plan == true && -n $profile ]]; then
        content=$(profile_config pi-plan "$profile")
        printf '%s\n' "$content" > "$plan"
        success 'Created: %s (%s models)' "$plan" "$profile"
    fi

    [[ -n $providers ]] || return 0
    if [[ $new_settings == false && -f $settings ]]; then
        provider=$(run_tool jq -r '.defaultProvider // empty' "$settings" 2> /dev/null || true)
        check_provider pi-settings "$settings" "$provider" "$providers"
    fi
    if [[ $new_plan == false && -f $plan ]]; then
        provider=$(run_tool jq -r '.provider // empty' "$plan" 2> /dev/null || true)
        check_provider pi-plan "$plan" "$provider" "$providers"
    fi
}

setup_omp_models() {
    local config=$1 starter=$BASEDIR/omp/config.yml
    local providers='' profile='' content provider

    if have_tool jq; then
        providers=$(omp_providers)
    else
        info 'jq not found: installing the OMP config without models'
    fi

    if [[ ! -e $config && ! -L $config ]]; then
        if have_tool jq; then
            choose_profile OMP "$providers"
        fi
        if [[ -n $profile ]]; then
            content=$(profile_config omp "$profile")
            printf '%s\n' "$content" | cat - "$starter" > "$config"
            success 'Created: %s (%s models)' "$config" "$profile"
        else
            copy_files "$starter" "$config"
        fi
        return 0
    fi

    [[ -f $config ]] || return 0
    if [[ $(shared_yaml "$config") != "$(shared_yaml "$starter")" ]]; then
        keeping "$config" "$starter"
    fi
    # Providers named by "role: provider/model" entries under modelRoles.
    for provider in $(awk '/^[^ #]/ { roles = /^modelRoles:/ }
            roles && /^ / && $2 ~ /\// { sub(/\/.*/, "", $2); gsub(/["\047]/, "", $2); print $2 }' \
            "$config" | sort -u); do
        check_provider omp "$config" "$provider" "$providers"
    done
}
