#!/bin/sh
set -eu

usage() {
    printf 'Usage: %s [-a]\n' "${0##*/}"
    printf '  -a  generate a feat commit with OpenCode (Copilot fallback) and push it\n'
}

AUTO_COMMIT=0
while [ "$#" -gt 0 ]; do
    case "$1" in
        -a)
            AUTO_COMMIT=1
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            usage >&2
            exit 2
            ;;
    esac
    shift
done

DOTFILES_ROOT=${DOTFILES_ROOT:-"$HOME/Projects/dotfiles"}
CONFIG_ROOT=$HOME/.config
SUCKLESS_ROOT=$HOME/Projects/suckless
TARGET_CONFIG=$DOTFILES_ROOT/config
TARGET_HOME=$DOTFILES_ROOT/home
TARGET_SUCKLESS=$DOTFILES_ROOT/suckless
TARGET_PROJECTS=$DOTFILES_ROOT/projects
TUI_VIEWER_ROOT=${TUI_VIEWER_ROOT:-"$HOME/Projects/tui-viewer"}

if [ ! -d "$DOTFILES_ROOT/.git" ]; then
    printf 'Not a Git repository: %s\n' "$DOTFILES_ROOT" >&2
    exit 1
fi
if ! command -v rsync >/dev/null 2>&1; then
    printf 'Required command not found: rsync\n' >&2
    exit 1
fi
if [ "$AUTO_COMMIT" -eq 1 ]; then
    if ! command -v opencode >/dev/null 2>&1 &&
        ! command -v copilot >/dev/null 2>&1; then
        printf 'Required command not found: opencode or copilot\n' >&2
        exit 1
    fi
    if [ -n "$(git -C "$DOTFILES_ROOT" status --porcelain --untracked-files=all)" ]; then
        printf 'Refusing -a with a dirty dotfiles worktree; review or commit existing changes first.\n' >&2
        exit 1
    fi
    if ! git -C "$DOTFILES_ROOT" symbolic-ref -q HEAD >/dev/null 2>&1; then
        printf 'Cannot auto-commit from a detached HEAD.\n' >&2
        exit 1
    fi
    if ! git -C "$DOTFILES_ROOT" rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' >/dev/null 2>&1; then
        printf 'Cannot auto-push: the current branch has no upstream.\n' >&2
        exit 1
    fi
fi

sync_config_file() {
    source=$CONFIG_ROOT/$1
    target=$TARGET_CONFIG/$1
    if [ ! -f "$source" ]; then
        printf 'Skipping unavailable configuration file: %s\n' "$source" >&2
        return 0
    fi
    mkdir -p "$(dirname "$target")"
    rsync -a "$source" "$target"
}

sync_home_file() {
    source=$HOME/$1
    if [ ! -f "$source" ]; then
        printf 'Skipping unavailable home configuration file: %s\n' "$source" >&2
        return 0
    fi
    rsync -a "$source" "$TARGET_HOME/"
}

sync_scid_options() {
    source=$HOME/.scid4.7/config/options.dat
    target=$TARGET_HOME/.scid4.7/config/options.dat
    if [ ! -f "$source" ]; then
        printf 'Skipping unavailable SCID options file: %s\n' "$source" >&2
        return 0
    fi
    mkdir -p "$(dirname "$target")"
    sed -e '/^set analysisCommand /d' -e 's/[[:space:]]*$//' "$source" > "$target"
}

is_feat_subject() {
    subject=$1
    [ "$(printf '%s\n' "$subject" | wc -l)" -eq 1 ] &&
        printf '%s\n' "$subject" |
            grep -Eq '^feat(\([[:alnum:]][[:alnum:]./_-]*\))?: .+'
}

for path in \
    btop/btop.conf \
    cava/config \
    doom/config.el \
    doom/init.el \
    doom/packages.el \
    fastfetch/config.jsonc \
    mimeapps.list \
    mpd/mpd.conf \
    nvim/init.lua \
    nvim/nvim-pack-lock.json \
    picom/picom.conf \
    Thunar/accels.scm \
    Thunar/uca.xml \
    xfce4/xfconf/xfce-perchannel-xml/displays.xml \
    xfce4/xfconf/xfce-perchannel-xml/keyboards.xml \
    xfce4/xfconf/xfce-perchannel-xml/thunar.xml \
    xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml \
    xfce4/xfconf/xfce-perchannel-xml/xfce4-session.xml \
    xfce4/xfconf/xfce-perchannel-xml/xfce4-keyboard-shortcuts.xml \
    xfce4/xfconf/xfce-perchannel-xml/xfce4-notifyd.xml \
    xfce4/xfconf/xfce-perchannel-xml/xfce4-power-manager.xml \
    xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml \
    xfce4/xfconf/xfce-perchannel-xml/xsettings.xml \
    systemd/user/closed-lid-ssh-inhibit.service \
    tmux/tmux.conf
do
    sync_config_file "$path"
done

mkdir -p "$TARGET_CONFIG/scripts"
rsync -a "$CONFIG_ROOT/scripts/" "$TARGET_CONFIG/scripts/"

for path in init.lua keymap.toml package.toml theme.toml yazi.toml; do
    sync_config_file "yazi/$path"
done

for name in .bashrc .bash_aliases .profile .vimrc .xinitrc .xprofile .fehbg; do
    sync_home_file "$name"
done

sync_scid_options

for name in dmenu dwm st; do
    source=$SUCKLESS_ROOT/$name
    target=$TARGET_SUCKLESS/$name
    if [ ! -d "$source" ]; then
        printf 'Missing suckless source directory: %s\n' "$source" >&2
        exit 1
    fi
    mkdir -p "$target"
    case $name in
        dmenu)
            rsync -a --exclude='/.git/' --exclude='/*.o' --exclude='/dmenu' --exclude='/stest' "$source/" "$target/"
            ;;
        dwm)
            rsync -a --exclude='/.git/' --exclude='/*.o' --exclude='/dwm' "$source/" "$target/"
            ;;
        st)
            rsync -a --exclude='/.git/' --exclude='/*.o' --exclude='/st' "$source/" "$target/"
            ;;
    esac
done

rsync -a "$SUCKLESS_ROOT/theme.h" "$TARGET_SUCKLESS/theme.h"

if [ ! -d "$TUI_VIEWER_ROOT" ]; then
    printf 'Skipping unavailable tui-viewer source directory: %s\n' "$TUI_VIEWER_ROOT" >&2
else
    mkdir -p "$TARGET_PROJECTS/tui-viewer"
    rsync -a --exclude='/.git/' --exclude='/tui-viewer' \
        "$TUI_VIEWER_ROOT/" "$TARGET_PROJECTS/tui-viewer/"
fi

printf 'Updated dotfiles snapshot at %s\n' "$DOTFILES_ROOT"
if [ "$AUTO_COMMIT" -eq 1 ]; then
    git -C "$DOTFILES_ROOT" add -A
    if ! git -C "$DOTFILES_ROOT" diff --cached --quiet; then
        staged_summary=$(git -C "$DOTFILES_ROOT" diff --cached --stat)
        prompt="Write one concise Conventional Commits subject for these dotfiles snapshot changes.
The type must be feat. Use imperative wording and keep it under 72 characters.
Return exactly one plain-text line, with no quotes, Markdown, or explanation.
Do not use tools or modify anything.

Staged change summary:
$staged_summary"
        commit_subject=
        if command -v opencode >/dev/null 2>&1 &&
            opencode_models=$(opencode models 2>/dev/null); then
            free_models=$(printf '%s\n' "$opencode_models" |
                awk '$1 == "opencode/big-pickle" || $1 ~ /^opencode\/.*-free$/ { print $1 }')
            for model in $free_models; do
                printf 'Trying OpenCode free model %s...\n' "$model" >&2
                if candidate=$(opencode run --model "$model" --format default "$prompt"); then
                    if is_feat_subject "$candidate"; then
                        commit_subject=$candidate
                        break
                    fi
                    printf 'OpenCode model %s returned an invalid subject.\n' "$model" >&2
                else
                    printf 'OpenCode model %s failed.\n' "$model" >&2
                fi
            done
        fi
        if [ -z "$commit_subject" ]; then
            if ! command -v copilot >/dev/null 2>&1; then
                printf 'No OpenCode free model worked and copilot is unavailable.\n' >&2
                exit 1
            fi
            printf 'Falling back to Copilot.\n' >&2
            if ! candidate=$(copilot --available-tools -p "$prompt" --output-format text --no-color); then
                printf 'Copilot failed to generate a commit subject.\n' >&2
                exit 1
            fi
            if ! is_feat_subject "$candidate"; then
                printf 'Copilot returned an invalid feat commit subject: %s\n' "$candidate" >&2
                exit 1
            fi
            commit_subject=$candidate
        fi
        git -C "$DOTFILES_ROOT" commit -m "$commit_subject"
    else
        printf 'No snapshot changes to commit.\n'
    fi
    if ! git -C "$DOTFILES_ROOT" push; then
        printf 'Push failed; any newly created commit remains local.\n' >&2
        exit 1
    fi
    printf 'Pushed dotfiles snapshot.\n'
else
    printf 'Review changes with: git -C "%s" status --short\n' "$DOTFILES_ROOT"
fi
