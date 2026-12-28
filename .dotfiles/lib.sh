#!/usr/bin/env bash
# Shared profile/feature selection for bootstrap.sh and dotfiles.sh.
# Sourced, not executed directly.

DOTFILES_META="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="${DOTFILES_ROOT:-$(dirname "$DOTFILES_META")}"

# Print the active profile name. DOTFILES_PROFILE overrides auto-detection.
detect_profile() {
    if [ -n "${DOTFILES_PROFILE:-}" ]; then
        printf '%s\n' "$DOTFILES_PROFILE"
        return
    fi

    case "$(uname -s)" in
        Darwin)
            printf 'macos\n'
            return
            ;;
    esac

    if [ -r /etc/os-release ] && grep -qi '^ID=steamos' /etc/os-release; then
        printf 'steamos\n'
    elif [ -r /etc/os-release ] && grep -Eq '^ID=(amzn|"amzn")$' /etc/os-release; then
        printf 'aws-linux\n'
    elif command -v pacman >/dev/null 2>&1; then
        printf 'arch-desktop\n'
    elif command -v apt-get >/dev/null 2>&1; then
        printf 'debian-desktop\n'
    elif command -v dnf >/dev/null 2>&1; then
        printf 'fedora-desktop\n'
    else
        printf 'arch-desktop\n'
    fi
}

# profile_field <profile> <column>  (1 = profile, 2 = features, 3 = backend)
profile_field() {
    local profile="$1" column="$2" line
    line="$(awk -F'|' -v p="$profile" '!/^#/ && $1 == p { print; exit }' "$DOTFILES_META/profiles.tsv")"
    if [ -z "$line" ]; then
        printf 'unknown profile: %s (see %s/profiles.tsv)\n' "$profile" "$DOTFILES_META" >&2
        return 1
    fi
    printf '%s\n' "$line" | cut -d'|' -f"$column"
}

profile_features() { profile_field "$1" 2; }
profile_backend() { profile_field "$1" 3; }

# has_feature <tag> — true when the active profile enables the tag.
has_feature() {
    case " $PROFILE_FEATURES " in
        *" $1 "*) return 0 ;;
        *) return 1 ;;
    esac
}

# matches_selection <id> <comma-separated tags>
# A package is selected when ALL of its tags are enabled by the profile and
# neither its id nor any of its tags is in DOTFILES_EXCLUDE.
matches_selection() {
    local id="$1" tags="$2" tag exclude
    local IFS=','

    for tag in $tags; do
        [ -n "$tag" ] || continue
        if ! has_feature "$tag"; then
            return 1
        fi
    done

    for exclude in ${DOTFILES_EXCLUDE:-}; do
        [ -n "$exclude" ] || continue
        if [ "$exclude" = "$id" ] || [[ ",$tags," == *",$exclude,"* ]]; then
            return 1
        fi
    done

    return 0
}

# Print the stow package directories selected by the active profile.
list_stow_packages() {
    local pkg tags
    while IFS='|' read -r pkg tags; do
        case "$pkg" in ''|'#'*) continue ;; esac
        if matches_selection "$pkg" "$tags" && [ -d "$DOTFILES_DIR/$pkg" ]; then
            printf '%s\n' "$pkg"
        fi
    done < "$DOTFILES_META/stow.tsv"
}
