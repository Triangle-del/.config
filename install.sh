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

count_entries() {
    local count=0 entry
    while IFS= read -r -d '' entry; do
        count=$((count + 1))
    done < <(find "$1" -mindepth 1 -print0)
    printf '%d' "$count"
}

progress_done=0
progress_total=$(( $(count_entries "$script_dir/home") + $(count_entries "$script_dir/config") ))
if [[ "$install_packages" == true ]]; then
    progress_total=$((progress_total + 4))
fi
if [[ "$build_suckless" == true ]]; then
    progress_total=$((progress_total + 3))
fi

show_progress() {
    local label=$1 width=24 percent filled i
    percent=$((progress_done * 100 / progress_total))
    filled=$((percent * width / 100))
    printf '[%3d%%] [' "$percent" >&2
    for ((i = 0; i < width; i++)); do
        if ((i < filled)); then
            printf '#' >&2
        else
            printf '-' >&2
        fi
    done
    printf '] %s\n' "$label" >&2
}

progress_advance() {
    progress_done=$((progress_done + $1))
}

progress_tick() {
    progress_advance 1 "$1"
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
    progress_tick 'Updated package indexes'
    show_progress 'Updated package indexes'
    printf 'Installing build dependencies...\n'
    install_build_dependencies
    progress_tick 'Installed build dependencies'
    show_progress 'Installed build dependencies'
    printf 'Installing desktop dependencies...\n'
    install_desktop_dependencies
    progress_tick 'Installed desktop dependencies'
    show_progress 'Installed desktop dependencies'
    printf 'Installing shell tool dependencies...\n'
    install_shell_tool_dependencies
    progress_tick 'Installed shell tool dependencies'
    show_progress 'Installed shell tool dependencies'
}

install_go() {
    local answer go_archive=go1.27.5.linux-amd64.tar.gz profile_entry
    profile_entry='export PATH="/usr/local/go/bin:$HOME/go/bin:$PATH"'

    if [[ "$dry_run" == true ]]; then
        printf 'Would prompt to install Go 1.27.5.\n'
        print_command curl -fLO https://go.dev/dl/go1.27.5.linux-amd64.tar.gz
        print_command sudo rm -rf /usr/local/go
        print_command sudo tar -C /usr/local -xzf "/tmp/$go_archive"
        printf 'Would add the Go PATH entry to %s/.profile if missing.\n' "$HOME"
        return
    fi

    if [[ ! -r /dev/tty ]]; then
        printf 'No terminal available; skipping Go installation.\n'
        return
    fi
    read -r -p 'Install Go 1.27.5? [y/N] ' answer </dev/tty || {
        printf 'Could not read confirmation; skipping Go installation.\n'
        return
    }
    case "$answer" in
        y|Y|yes|YES|Yes) ;;
        *) printf 'Skipping Go installation.\n'; return ;;
    esac

    command -v curl >/dev/null 2>&1 || {
        printf 'curl is required to install Go.\n' >&2
        return 1
    }
    if (( EUID != 0 )) && ! command -v sudo >/dev/null 2>&1; then
        printf 'sudo is required to install Go under /usr/local.\n' >&2
        return 1
    fi

    (cd /tmp && curl -fLO https://go.dev/dl/go1.27.5.linux-amd64.tar.gz)
    if (( EUID == 0 )); then
        rm -rf /usr/local/go
        tar -C /usr/local -xzf "/tmp/$go_archive"
    else
        sudo rm -rf /usr/local/go
        sudo tar -C /usr/local -xzf "/tmp/$go_archive"
    fi
    if [[ ! -f "$HOME/.profile" ]] || ! grep -Fxq "$profile_entry" "$HOME/.profile"; then
        printf '%s\n' "$profile_entry" >> "$HOME/.profile"
    fi
    export PATH="/usr/local/go/bin:$HOME/go/bin:$PATH"
    printf 'Installed Go 1.27.5. Start a new shell to use the updated PATH.\n'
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
            if [[ -d "$source" ]]; then
                local descendants
                descendants=$(count_entries "$source")
                progress_advance "$((descendants + 1))" "Already linked ${destination#"$HOME"/}"
            else
                progress_tick "Already linked ${destination#"$HOME"/}"
            fi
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
        progress_tick "Processed ${destination#"$HOME"/}"
    elif [[ "$dry_run" == true ]]; then
        printf 'Would link %s -> %s\n' "$destination" "$source"
        progress_tick "Planned ${destination#"$HOME"/}"
    elif [[ ! -e "$destination" && ! -L "$destination" ]]; then
        mkdir -p "$(dirname -- "$destination")"
        ln -s "$source" "$destination"
        printf 'Linked %s\n' "$destination"
        progress_tick "Linked ${destination#"$HOME"/}"
    fi
}

show_progress 'Starting installation'

if [[ "$install_packages" == true ]]; then
    install_dependencies
fi

while IFS= read -r -d '' source; do
    install_path "$source" "$HOME/${source##*/}"
done < <(find "$script_dir/home" -mindepth 1 -maxdepth 1 -print0)
show_progress 'Installed home configuration'

if [[ "$dry_run" != true ]]; then
    mkdir -p "$HOME/.config"
fi
while IFS= read -r -d '' source; do
    install_path "$source" "$HOME/.config/${source##*/}"
done < <(find "$script_dir/config" -mindepth 1 -maxdepth 1 -print0)
show_progress 'Installed application configuration'

install_go

if [[ "$build_suckless" == true ]]; then
    if [[ "$dry_run" == true ]]; then
        printf 'Would prompt for confirmation before installing suckless tools system-wide.\n'
        for program in dmenu dwm st; do
            print_command sudo make -C "$script_dir/suckless/$program" clean install
            progress_tick "Planned $program installation"
            show_progress "Planned $program installation"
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
                    progress_tick "Installed $program"
                    show_progress "Installed $program"
                done
                ;;
            *)
                printf 'Skipping suckless installation.\n'
                build_suckless=false
                progress_total=$((progress_total - 3))
                show_progress 'Skipped suckless installation'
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
