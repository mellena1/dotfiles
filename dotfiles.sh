#!/usr/bin/env bash
# Manage the selected dotfiles: stow/unstow configs and systemd user services.
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=.dotfiles/lib.sh
source "$SCRIPT_DIR/.dotfiles/lib.sh"

usage() {
    cat <<'EOF'
Usage: ./dotfiles.sh [command]

Commands (default: all):
  stow              Symlink the selected config packages into $HOME
  delete            Remove those symlinks
  opencode-cli      Build ~/.config/opencode/cli.json from base + local layer
  enable-services   Enable selected systemd user services
  disable-services  Disable them and re-stow systemd unit links
  all               stow + opencode-cli + enable-services (default)

Environment overrides: DOTFILES_PROFILE, DOTFILES_EXCLUDE
EOF
}

init_selection() {
    PROFILE="$(detect_profile)"
    PROFILE_FEATURES="$(profile_features "$PROFILE")"
    DOTFILES_EXCLUDE="${DOTFILES_EXCLUDE:-}"

    STOW_PACKAGES=()
    local pkg
    while IFS= read -r pkg; do
        STOW_PACKAGES+=("$pkg")
    done < <(list_stow_packages)
}

selected_services() {
    case " ${STOW_PACKAGES[*]} " in
        *" systemd "*) ;;
        *) return 0 ;;
    esac

    local svc
    for svc in "$DOTFILES_DIR"/systemd/.config/systemd/user/*.service; do
        [ -e "$svc" ] || continue
        basename "$svc"
    done
}

# No directory folding: link files individually so apps that write into config
# dirs (e.g. systemctl's *.target.wants/) can't write through into this repo.
cmd_stow() {
    if [ "${#STOW_PACKAGES[@]}" -eq 0 ]; then
        echo "No stow packages selected for profile $PROFILE" >&2
        return
    fi
    echo "Stowing (profile: $PROFILE): ${STOW_PACKAGES[*]}"
    stow --verbose --dir="$DOTFILES_DIR" --target="$HOME" --restow --no-folding "${STOW_PACKAGES[@]}"
}

cmd_delete() {
    echo "Deleting stow links (profile: $PROFILE): ${STOW_PACKAGES[*]}"
    stow --verbose --dir="$DOTFILES_DIR" --target="$HOME" --delete --no-folding "${STOW_PACKAGES[@]}"
}

# cli.json can't be stowed (opencode rewrites it in place), so build it instead.
cmd_opencode_cli() {
    sh "$DOTFILES_DIR/opencode/merge-cli-config.sh"
}

cmd_enable_services() {
    local services=()
    local svc
    while IFS= read -r svc; do
        [ -n "$svc" ] && services+=("$svc")
    done < <(selected_services)

    if [ "${#services[@]}" -eq 0 ]; then
        echo "systemd package not selected, skipping service enable"
        return
    fi

    if ! command -v systemctl >/dev/null 2>&1 || [ ! -d /run/systemd/system ]; then
        echo "systemd not running, skipping service enable"
        return
    fi

    for svc in "${services[@]}"; do
        cmd="$(sed -n 's/^ExecStart=//p' "$DOTFILES_DIR/systemd/.config/systemd/user/$svc" | head -n1 | sed 's/^-//' | cut -d' ' -f1 | sed "s|%h|$HOME|g")"
        if [ -n "$cmd" ] && [ ! -x "$cmd" ]; then
            echo "skipping $svc ($cmd not installed)"
        else
            systemctl --user enable --now "$svc"
        fi
    done
}

# systemctl disable also removes the stow-created unit symlinks, so re-stow
# them afterward. Only the generated *.wants links should go away.
cmd_disable_services() {
    local services=()
    local svc
    while IFS= read -r svc; do
        [ -n "$svc" ] && services+=("$svc")
    done < <(selected_services)

    if [ "${#services[@]}" -eq 0 ]; then
        echo "systemd package not selected, skipping service disable"
        return
    fi

    if command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
        for svc in "${services[@]}"; do
            systemctl --user disable --now "$svc" || true
        done
        stow --dir="$DOTFILES_DIR" --target="$HOME" --restow --no-folding systemd
        systemctl --user daemon-reload
    else
        echo "systemd not running, skipping service disable"
    fi
}

main() {
    local command="${1:-all}"
    [ $# -gt 0 ] && shift

    case "$command" in
        -h|--help|help)
            usage
            exit 0
            ;;
        stow|delete|opencode-cli|enable-services|disable-services|all)
            ;;
        *)
            echo "Unknown command: $command" >&2
            usage >&2
            exit 1
            ;;
    esac

    if [ $# -gt 0 ]; then
        echo "Unexpected arguments: $*" >&2
        usage >&2
        exit 1
    fi

    init_selection

    case "$command" in
        stow) cmd_stow ;;
        delete) cmd_delete ;;
        opencode-cli) cmd_opencode_cli ;;
        enable-services) cmd_enable_services ;;
        disable-services) cmd_disable_services ;;
        all)
            cmd_stow
            cmd_opencode_cli
            cmd_enable_services
            ;;
    esac
}

main "$@"
