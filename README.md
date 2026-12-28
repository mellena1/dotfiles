# dotfiles

My very boring dotfiles

## My Setup
- Nvim as the editor
- Hyprland for my Linux window manager
- Ghostty as my terminal of choice
- Zsh for my shell with oh-my-zsh for theming/plugins

## Installation

There is an included bootstrap.sh script to install all dependencies, backup existing dotfiles if needed, and symlink everything from here.

```bash
./bootstrap.sh
```

### Profiles and per-system selection

What gets installed/stowed depends on the detected profile (see `.dotfiles/profiles.tsv`):

| profile | features | package backend |
| --- | --- | --- |
| `steamos` | `cli linux` | Homebrew (installed automatically if missing) |
| `arch-desktop` | `cli desktop wayland linux` | pacman + AUR |
| `debian-desktop` | `cli desktop wayland linux` | apt |
| `fedora-desktop` | `cli desktop wayland linux` | dnf |
| `aws-linux` | `cli linux` | Homebrew (user-local on x86-64 Amazon Linux) |
| `macos` | `cli desktop macos` | Homebrew |

- Package definitions/backends live in `.dotfiles/packages.tsv`.
- Which config dirs get stowed lives in `.dotfiles/stow.tsv`.
- A package/config is selected only when all of its tags are enabled.

On SteamOS this gives a CLI-only setup (zsh, nvim, tmux, opencode, ghostty, and CLI tools via Homebrew); Hyprland/waybar/rofi/dunst/systemd configs and hex are skipped. Bootstrap also sets zsh as the login shell and keeps `/etc/shells` across atomic updates via `/etc/atomic-update.conf.d/90-dotfiles-shell.conf`.

Override the profile or skip individual ids/tags:

```bash
./bootstrap.sh --profile steamos
./bootstrap.sh --exclude hex,wtype
DOTFILES_PROFILE=steamos DOTFILES_EXCLUDE=wtype ./dotfiles.sh stow
```

`--skip-packages` stows configs without installing anything. `./dotfiles.sh` manages the dotfiles without reinstalling packages:

```bash
./dotfiles.sh stow             # symlink selected packages
./dotfiles.sh delete           # remove those symlinks
./dotfiles.sh opencode-cli     # rebuild ~/.config/opencode/cli.json
./dotfiles.sh enable-services  # enable selected systemd user services
./dotfiles.sh disable-services
./dotfiles.sh all              # stow + opencode-cli + enable-services
```

It also respects `DOTFILES_PROFILE` / `DOTFILES_EXCLUDE`.

On x86-64 Amazon Linux, bootstrap auto-detects `aws-linux`; you can also pass
`./bootstrap.sh --profile aws-linux`. It reuses Homebrew if present; otherwise
it installs Homebrew into `~/.linuxbrew` without root. It leaves existing CLI
tools in place and skips desktop packages and user services.

## Local Overrides
- `~/.gitconfig.local` - machine-specific git settings
- `~/.zshrc-local` - machine-specific shell configuration

## Credits
Setup based on [this great article](https://venthur.de/2021-12-19-managing-dotfiles-with-stow.html)
