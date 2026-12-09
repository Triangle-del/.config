#!/usr/bin/env bash
set -euo pipefail

usage() {
    cat <<EOF
Usage: ${0##*/} [--dry-run] [--skip-packages] [--skip-build]

Install the dotfiles, required X11/build dependencies, and local suckless tools.
Dependency installation currently supports Linux Mint and other apt-based systems.

Options:
  --dry-run        Show planned changes without modifying the system or home directory.
  --skip-packages  Do not install system packages.
  --skip-build     Do not build and install dwm, dmenu, and st.
  -h, --help       Show this help.
EOF
}

install_packages=true
build_suckless=true
dry_run=false
while (($#)); do
    case "$1" in
        --dry-run) dry_run=true ;;
        --skip-packages) install_packages=false ;;
        --skip-build) build_suckless=false ;;
        -h|--help) usage; exit 0 ;;
        *) printf 'Unknown option: %s\n' "$1" >&2; usage >&2; exit 2 ;;
    esac
    shift
done

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
[[ -d "$script_dir/home" && -d "$script_dir/config" && -d "$script_dir/suckless" ]] || {
    printf 'Run this script from a complete dotfiles checkout.\n' >&2
    exit 1
}

declare -a privilege=()

print_command() {
    printf 'DRY RUN:'
    printf ' %q' "$@"
    printf '\n'
}

apt_install() {
    if [[ "$dry_run" == true ]]; then
        print_command "${privilege[@]}" apt-get install -y "$@"
    else
        "${privilege[@]}" apt-get install -y "$@"
    fi
}

install_build_dependencies() {
    apt_install build-essential pkg-config libx11-dev libxinerama-dev libxft-dev \
        libfontconfig1-dev libfreetype6-dev libharfbuzz-dev libimlib2-dev
}

install_desktop_dependencies() {
    apt_install xorg xinit x11-xserver-utils x11-xkb-utils feh picom \
        pipewire-bin wireplumber pulseaudio-utils
}

install_shell_tool_dependencies() {
    apt_install tmux fzf fd-find ripgrep
}

install_dependencies() {
    if ! command -v apt-get >/dev/null 2>&1; then
        printf 'Dependency installation requires apt-get (Linux Mint or another apt-based distribution).\n' >&2
        return 1
    fi

    if (( EUID != 0 )); then
        if command -v sudo >/dev/null 2>&1 || [[ "$dry_run" == true ]]; then
            privilege=(sudo)
        else
            printf 'sudo is required to install system packages; run as root or use --skip-packages.\n' >&2
            return 1
        fi
    else
        privilege=()
    fi

    printf 'Updating apt package indexes...\n'
    if [[ "$dry_run" == true ]]; then
        print_command "${privilege[@]}" apt-get update
    else
        "${privilege[@]}" apt-get update
    fi
    printf 'Installing build dependencies...\n'
    install_build_dependencies
    printf 'Installing desktop dependencies...\n'
    install_desktop_dependencies
    printf 'Installing shell tool dependencies...\n'
    install_shell_tool_dependencies
}

backup_dir=
backup_existing() {
    local destination=$1 relative
    if [[ -z "$backup_dir" ]]; then
        if [[ "$dry_run" == true ]]; then
            printf 'Would back up %s under %s/.dotfiles-backup/\n' "$destination" "$HOME"
            return
        fi
        mkdir -p "$HOME/.dotfiles-backup"
        backup_dir=$(mktemp -d "$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S).XXXXXX")
    fi
    relative=${destination#"$HOME"/}
    mkdir -p "$backup_dir/$(dirname -- "$relative")"
    mv -- "$destination" "$backup_dir/$relative"
    printf 'Backed up %s to %s\n' "$destination" "$backup_dir/$relative"
}

install_path() {
    local source=$1 destination=$2 child
    if [[ -L "$destination" ]]; then
        if [[ "$(readlink -- "$destination")" == "$source" ]]; then
            return
        fi
        backup_existing "$destination"
    elif [[ -e "$destination" && ! -d "$source" ]]; then
        backup_existing "$destination"
    elif [[ -e "$destination" && ! -d "$destination" ]]; then
        backup_existing "$destination"
    fi

    if [[ -d "$source" ]]; then
        if [[ "$dry_run" != true ]]; then
            mkdir -p "$destination"
        fi
        while IFS= read -r -d '' child; do
            install_path "$child" "$destination/${child##*/}"
        done < <(find "$source" -mindepth 1 -maxdepth 1 -print0)
    elif [[ "$dry_run" == true ]]; then
        printf 'Would link %s -> %s\n' "$destination" "$source"
    elif [[ ! -e "$destination" && ! -L "$destination" ]]; then
        mkdir -p "$(dirname -- "$destination")"
        ln -s "$source" "$destination"
        printf 'Linked %s\n' "$destination"
    fi
}

if [[ "$install_packages" == true ]]; then
    install_dependencies
fi

while IFS= read -r -d '' source; do
    install_path "$source" "$HOME/${source##*/}"
done < <(find "$script_dir/home" -mindepth 1 -maxdepth 1 -print0)

if [[ "$dry_run" != true ]]; then
    mkdir -p "$HOME/.config"
fi
while IFS= read -r -d '' source; do
    install_path "$source" "$HOME/.config/${source##*/}"
done < <(find "$script_dir/config" -mindepth 1 -maxdepth 1 -print0)

if [[ "$build_suckless" == true ]]; then
    if [[ "$dry_run" == true ]]; then
        printf 'Would prompt for confirmation before installing suckless tools system-wide.\n'
        for program in dmenu dwm st; do
            print_command sudo make -C "$script_dir/suckless/$program" clean install
        done
    else
        if ! command -v sudo >/dev/null 2>&1; then
            printf 'sudo is required to install suckless tools system-wide; use --skip-build to omit them.\n' >&2
            exit 1
        fi
        if [[ ! -r /dev/tty ]]; then
            printf 'Cannot prompt for system-wide suckless installation without a terminal; use --skip-build to omit it.\n' >&2
            exit 1
        fi
        read -r -p 'Build and install dmenu, dwm, and st system-wide with sudo? [y/N] ' answer </dev/tty || {
            printf 'Could not read confirmation; skipping suckless installation.\n' >&2
            exit 1
        }
        case "$answer" in
            y|Y|yes|YES|Yes)
                for program in dmenu dwm st; do
                    printf 'Building and installing %s...\n' "$program"
                    sudo make -C "$script_dir/suckless/$program" clean install
                done
                ;;
            *)
                printf 'Skipping suckless installation.\n'
                build_suckless=false
                ;;
        esac
    fi
fi

if [[ "$dry_run" == true ]]; then
    printf 'Dry run complete; no changes were made.\n'
elif [[ "$build_suckless" == false ]]; then
    printf 'Dotfiles installed; suckless installation was skipped.\n'
else
    printf 'Dotfiles installed. Start dwm with startx, or select it from your display manager.\n'
fi
