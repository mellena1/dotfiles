#!/usr/bin/env bash
# Prints the stow package directories selected by the active profile.
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

PROFILE="$(detect_profile)"
PROFILE_FEATURES="$(profile_features "$PROFILE")"
DOTFILES_EXCLUDE="${DOTFILES_EXCLUDE:-}"

list_stow_packages
