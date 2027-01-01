#!/usr/bin/env bash

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=.dotfiles/lib.sh
source "$SCRIPT_DIR/.dotfiles/lib.sh"

usage() {
    cat <<'EOF'
Usage: ./bootstrap.sh [--profile NAME] [--exclude IDS] [--skip-packages]

  --profile NAME    Force a profile from .dotfiles/profiles.tsv
                    (default: auto-detect from the OS)
  --exclude IDS     Comma-separated package ids or tags to skip
                    (e.g. --exclude hex,wtype)
  --skip-packages   Only stow configs; don't install packages

Environment overrides: DOTFILES_PROFILE, DOTFILES_EXCLUDE
EOF
}

parse_args() {
    while [ $# -gt 0 ]; do
        case "$1" in
            --profile)
                DOTFILES_PROFILE="${2:?--profile needs a value}"
                shift 2
                ;;
            --profile=*)
                DOTFILES_PROFILE="${1#*=}"
                shift
                ;;
            --exclude)
                DOTFILES_EXCLUDE="${2:?--exclude needs a value}"
                shift 2
                ;;
            --exclude=*)
                DOTFILES_EXCLUDE="${1#*=}"
                shift
                ;;
            --skip-packages)
                SKIP_PACKAGES=1
                shift
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            *)
                error "Unknown argument: $1"
                usage
                exit 1
                ;;
        esac
    done
}

# Detect OS
detect_os() {
    case "$(uname -s)" in
        Linux*)     OS=Linux;;
        Darwin*)    OS=macOS;;
        *)          OS=Unknown;;
    esac
    info "Detected OS: $OS"
}

# Check if command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

activate_homebrew() {
    if [ -x /home/linuxbrew/.linuxbrew/bin/brew ]; then
        eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
    elif [ -x "$HOME/.linuxbrew/bin/brew" ]; then
        eval "$("$HOME/.linuxbrew/bin/brew" shellenv)"
    fi
}

# Homebrew is the package backend for the SteamOS and macOS profiles.
ensure_brew() {
    if ! command_exists brew; then
        activate_homebrew
    fi
    if command_exists brew; then
        return
    fi

    if [ "$OS" = "macOS" ]; then
        error "Homebrew not found. Install from https://brew.sh"
        exit 1
    fi

    local installer
    local -a install_args=()
    if [ "$PROFILE" = aws-linux ]; then
        install_args=(--path "$HOME/.linuxbrew")
    fi
    info "Installing Homebrew (Linux)..."
    if ! installer=$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh) ||
        ! NONINTERACTIVE=1 /bin/bash -c "$installer" homebrew-install "${install_args[@]}" </dev/null; then
        error "Homebrew installation failed"
        exit 1
    fi

    activate_homebrew

    if ! command_exists brew; then
        error "Homebrew installed but not found on PATH"
        error "Add Homebrew's bin directory to your shell PATH"
        exit 1
    fi
}

ensure_backend() {
    case "$BACKEND" in
        brew)
            ensure_brew
            ;;
        pacman)
            if ! command_exists pacman; then
                error "pacman not found"
                exit 1
            fi
            ;;
        apt)
            if ! command_exists apt-get; then
                error "apt-get not found"
                exit 1
            fi
            sudo apt-get update || warn "apt-get update failed; continuing"
            ;;
        dnf)
            if ! command_exists dnf; then
                error "dnf not found"
                exit 1
            fi
            ;;
        *)
            error "Unknown package backend: $BACKEND"
            exit 1
            ;;
    esac
}

# Best-effort install: a failure is reported but doesn't stop the bootstrap.
try_install() {
    local desc="$1"
    shift
    info "Installing $desc..."
    if ! "$@"; then
        warn "Failed to install $desc; continuing"
        return 1
    fi
}

install_pacman_pkg() {
    local id="$1" pkg="$2"
    if command_exists yay; then
        try_install "$id" yay -S --needed --noconfirm "$pkg" || true
    elif command_exists paru; then
        try_install "$id" paru -S --needed --noconfirm "$pkg" || true
    else
        try_install "$id" sudo pacman -S --needed --noconfirm "$pkg" || true
    fi
}

install_aur_pkg() {
    local id="$1" pkg="$2"

    if command_exists yay; then
        try_install "$id" yay -S --needed --noconfirm "$pkg" || true
    elif command_exists paru; then
        try_install "$id" paru -S --needed --noconfirm "$pkg" || true
    elif command_exists pacman && pacman -Q "$pkg" >/dev/null 2>&1; then
        info "$id already installed"
    elif command_exists pacman; then
        info "Installing $id from AUR..."
        local tmpdir
        tmpdir="$(mktemp -d)"
        if git clone "https://aur.archlinux.org/$pkg.git" "$tmpdir/$pkg" &&
            (cd "$tmpdir/$pkg" && makepkg -si --noconfirm); then
            info "Installed $id"
        else
            warn "Failed to install $id from AUR; continuing"
        fi
        rm -rf "$tmpdir"
    else
        warn "Cannot install $id: no pacman/AUR helper available"
    fi
}

not_none() {
    [ -n "$1" ] && [ "$1" != "-" ]
}

# install_manifest_package <id> <brew> <brew_cask> <pacman> <aur> <apt> <dnf>
install_manifest_package() {
    local id="$1" brew="$2" cask="$3" pacman="$4" aur="$5" apt="$6" dnf="$7"

    case "$BACKEND" in
        brew)
            if not_none "$brew"; then
                try_install "$id" brew install "$brew" || true
            elif not_none "$cask"; then
                try_install "$id" brew install --cask "$cask" || true
            else
                info "Skipping $id (not available via Homebrew)"
            fi
            ;;
        pacman)
            if not_none "$pacman"; then
                install_pacman_pkg "$id" "$pacman"
            elif not_none "$aur"; then
                install_aur_pkg "$id" "$aur"
            else
                info "Skipping $id (not available via pacman/AUR)"
            fi
            ;;
        apt)
            if not_none "$apt"; then
                try_install "$id" sudo apt-get install -y "$apt" || true
            else
                info "Skipping $id (not available via apt)"
            fi
            ;;
        dnf)
            if not_none "$dnf"; then
                try_install "$id" sudo dnf install -y "$dnf" || true
            else
                info "Skipping $id (not available via dnf)"
            fi
            ;;
    esac
}

# Install packages from the manifest that match the active profile/excludes.
install_packages() {
    ensure_backend

    local id tags brew cask pacman aur apt dnf
    while IFS='|' read -r id tags brew cask pacman aur apt dnf; do
        case "$id" in ''|'#'*) continue ;; esac
        if ! matches_selection "$id" "$tags"; then
            continue
        fi
        if [ "$PROFILE" = aws-linux ] && command_exists "$id"; then
            continue
        fi
        install_manifest_package "$id" "$brew" "$cask" "$pacman" "$aur" "$apt" "$dnf"
    done < "$DOTFILES_META/packages.tsv"
}

# Install oh-my-zsh
install_oh_my_zsh() {
    if [ -d "$HOME/.oh-my-zsh" ]; then
        info "oh-my-zsh already installed"
        return
    fi

    info "Installing oh-my-zsh..."
    sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
}

# Install zsh plugins
install_zsh_plugins() {
    local ZSH_CUSTOM="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"

    # Powerlevel10k
    if [ ! -d "$ZSH_CUSTOM/themes/powerlevel10k" ]; then
        info "Installing Powerlevel10k..."
        git clone --depth=1 https://github.com/romkatv/powerlevel10k.git "$ZSH_CUSTOM/themes/powerlevel10k"
    else
        info "Powerlevel10k already installed"
    fi

    # zsh-autosuggestions
    if [ ! -d "$ZSH_CUSTOM/plugins/zsh-autosuggestions" ]; then
        info "Installing zsh-autosuggestions..."
        git clone https://github.com/zsh-users/zsh-autosuggestions "$ZSH_CUSTOM/plugins/zsh-autosuggestions"
    else
        info "zsh-autosuggestions already installed"
    fi

    # zsh-syntax-highlighting
    if [ ! -d "$ZSH_CUSTOM/plugins/zsh-syntax-highlighting" ]; then
        info "Installing zsh-syntax-highlighting..."
        git clone https://github.com/zsh-users/zsh-syntax-highlighting.git "$ZSH_CUSTOM/plugins/zsh-syntax-highlighting"
    else
        info "zsh-syntax-highlighting already installed"
    fi
}

# Backup existing configs
backup_configs() {
    local backup_dir="$HOME/.dotfiles-backup-$(date +%Y%m%d-%H%M%S)"
    local files_to_backup=(".zshrc" ".zsh-alias" ".zshrc-mine" ".p10k.zsh" ".tmux.conf" ".gitconfig")
    local needs_backup=false

    for file in "${files_to_backup[@]}"; do
        if [ -f "$HOME/$file" ] && [ ! -L "$HOME/$file" ]; then
            if [ "$needs_backup" = false ]; then
                info "Backing up existing configs to $backup_dir"
                mkdir -p "$backup_dir"
                needs_backup=true
            fi
            warn "Backing up existing $file"
            mv "$HOME/$file" "$backup_dir/"
        fi
    done

    if [ "$needs_backup" = true ]; then
        DOTFILES_BACKUP_DIR="$backup_dir"
        info "Backup complete at $backup_dir"
    fi
}

# Setup gitconfig.local
setup_gitconfig_local() {
    if [ -f "$HOME/.gitconfig.local" ]; then
        info ".gitconfig.local already exists"
        return
    fi

    info "Creating .gitconfig.local template..."
    cat > "$HOME/.gitconfig.local" << 'EOF'
# Local git configuration
# Add machine-specific settings here

# Example: GPG signing
# [commit]
# 	gpgsign = true
# [user]
# 	signingkey = YOUR_KEY_HERE

# Example: Credential helpers
# [credential]
# 	helper = osxkeychain  # macOS
# 	helper = cache        # Linux
EOF
    info "Edit ~/.gitconfig.local for machine-specific git settings"
}

restore_missing_configs() {
    [ -n "${DOTFILES_BACKUP_DIR:-}" ] || return 0
    local file
    for file in .gitconfig .tmux.conf; do
        if [ ! -e "$HOME/$file" ] && [ ! -L "$HOME/$file" ] && [ -f "$DOTFILES_BACKUP_DIR/$file" ]; then
            cp -p -- "$DOTFILES_BACKUP_DIR/$file" "$HOME/$file"
        fi
    done
}

# Run stow for the packages selected by the active profile.
run_stow() {
    info "Stowing dotfiles from $DOTFILES_DIR..."
    DOTFILES_PROFILE="$PROFILE" DOTFILES_EXCLUDE="${DOTFILES_EXCLUDE:-}" "$SCRIPT_DIR/dotfiles.sh" stow
}

# ~/.claude is not a stow package (it holds runtime state), so this one link is
# created by hand. It exposes the merged committed + local skill set to Claude.
setup_claude_skills() {
    local link="$HOME/.claude/skills"

    # Absent on machines without Claude. The skills themselves are still stowed
    # to ~/.agents/skills, so nothing is lost by skipping.
    if [ ! -d "$HOME/.claude" ]; then
        info "~/.claude not present, skipping skills link"
        return
    fi

    if [ -L "$link" ]; then
        info "~/.claude/skills already linked"
        return
    fi

    if [ -e "$link" ]; then
        info "~/.claude/skills exists and is not a symlink; move its contents into"
        info "  dotfiles agents/.agents/skills/ (public) or agents-local/.agents/skills/ (local),"
        info "  then remove it and re-run bootstrap."
        return
    fi

    ln -s ../.agents/skills "$link"
    info "Linked ~/.claude/skills -> ../.agents/skills"
}

# On SteamOS, set zsh as the login shell and preserve /etc/shells across
# atomic OS updates (/etc/passwd is already on SteamOS's default keep-list).
setup_steamos_login_shell() {
    if [ "$PROFILE" != "steamos" ] || ! grep -qi '^ID=steamos' /etc/os-release 2>/dev/null; then
        return 0
    fi

    local zsh_path
    zsh_path="$(command -v zsh || true)"
    if [ -z "$zsh_path" ]; then
        warn "zsh not found; skipping login shell setup"
        return 0
    fi

    local user="${USER:-$(id -un)}"
    info "Configuring zsh as login shell for $user ($zsh_path)..."

    if ! sudo mkdir -p /etc/atomic-update.conf.d; then
        warn "Could not create /etc/atomic-update.conf.d; skipping login shell setup"
        return 0
    fi

    if ! printf '%s\n' \
        '# Preserve /etc/shells across SteamOS atomic updates (added by dotfiles bootstrap).' \
        '/etc/shells' |
        sudo tee /etc/atomic-update.conf.d/90-dotfiles-shell.conf >/dev/null; then
        warn "Could not write atomic-update keep-list; skipping login shell setup"
        return 0
    fi

    if [ ! -f /etc/shells ] && ! sudo touch /etc/shells; then
        warn "Could not create /etc/shells; skipping login shell setup"
        return 0
    fi

    if ! grep -qxF "$zsh_path" /etc/shells; then
        if ! printf '%s\n' "$zsh_path" | sudo tee -a /etc/shells >/dev/null; then
            warn "Could not add $zsh_path to /etc/shells"
            return 0
        fi
    fi

    local current_shell
    current_shell="$(getent passwd "$user" 2>/dev/null | cut -d: -f7 || true)"
    if [ "$current_shell" != "$zsh_path" ]; then
        if ! sudo chsh -s "$zsh_path" "$user"; then
            warn "Could not change login shell; run: sudo chsh -s $zsh_path $user"
            return 0
        fi
    fi

    info "Login shell set to $zsh_path"
}

# Main installation
main() {
    parse_args "$@"

    info "Starting dotfiles bootstrap..."
    echo

    detect_os

    if [ "$OS" = "Unknown" ]; then
        error "Unsupported operating system"
        exit 1
    fi

    PROFILE="$(detect_profile)"
    PROFILE_FEATURES="$(profile_features "$PROFILE")"
    BACKEND="$(profile_backend "$PROFILE")"
    if [ "$PROFILE" = aws-linux ]; then
        export HOMEBREW_NO_SUDO=1
        export PATH="$HOME/.local/bin:$HOME/.opencode/bin:$PATH"
        export DOTFILES_EXCLUDE="wl-clipboard,wtype${DOTFILES_EXCLUDE:+,$DOTFILES_EXCLUDE}"
        activate_homebrew
    fi
    info "Profile: $PROFILE (features: $PROFILE_FEATURES, backend: $BACKEND)"
    if [ -n "${DOTFILES_EXCLUDE:-}" ]; then
        info "Excluding: $DOTFILES_EXCLUDE"
    fi

    if [ "${SKIP_PACKAGES:-0}" = "1" ]; then
        info "Skipping package installation"
    else
        info "Installing dependencies..."
        install_packages
    fi

    if has_feature cli; then
        info "Setting up shell environment..."
        install_oh_my_zsh
        install_zsh_plugins
    fi

    info "Backing up existing configs..."
    backup_configs

    info "Setting up dotfiles..."
    if ! run_stow; then
        if [ "$PROFILE" = aws-linux ]; then
            restore_missing_configs
        fi
        exit 1
    fi
    DOTFILES_PROFILE="$PROFILE" DOTFILES_EXCLUDE="${DOTFILES_EXCLUDE:-}" "$SCRIPT_DIR/dotfiles.sh" enable-services

    info "Setting up local configs..."
    setup_gitconfig_local
    setup_claude_skills

    setup_steamos_login_shell
    if matches_selection opencode cli; then
        "$SCRIPT_DIR/dotfiles.sh" opencode-cli
    fi

    echo
    info "Bootstrap complete!"
    if [ "$PROFILE" = aws-linux ] && [ -x "$HOME/.linuxbrew/bin/zsh" ]; then
        info "Start Zsh with: exec \"$HOME/.linuxbrew/bin/zsh\""
    else
        info "Please restart your shell or run: exec zsh"
    fi
}

main "$@"
