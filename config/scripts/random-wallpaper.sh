#!/usr/bin/env bash
set -euo pipefail

pictures_dir=$HOME/Pictures/wallpapers
state_file=$HOME/.cache/random-wallpaper.last
restore_cached=false

while getopts ':s' option; do
    case "$option" in
        s) restore_cached=true ;;
        *)
            printf 'Usage: %s [-s]\n' "$0" >&2
            exit 2
            ;;
    esac
done
shift "$((OPTIND - 1))"

if (( $# > 0 )); then
    printf 'Usage: %s [-s]\n' "$0" >&2
    exit 2
fi

if [[ "$restore_cached" == false && ! -d "$pictures_dir" ]]; then
    printf 'Pictures directory not found: %s\n' "$pictures_dir" >&2
    exit 1
fi

if ! command -v feh >/dev/null 2>&1; then
    printf 'Required command not found: feh\n' >&2
    exit 1
fi

if [[ "$restore_cached" == true ]]; then
    if [[ ! -f "$state_file" ]]; then
        printf 'Cached wallpaper not found: %s\n' "$state_file" >&2
        exit 1
    fi

    IFS= read -r image < "$state_file" || true
    if [[ -z "${image:-}" || ! -f "$image" ]]; then
        printf 'Cached wallpaper is unavailable: %s\n' "$state_file" >&2
        exit 1
    fi

    feh --bg-fill "$image"
    exit
fi

mapfile -d '' -t images < <(
    find "$pictures_dir" -type f \( \
        -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o \
        -iname '*.gif' -o -iname '*.bmp' -o -iname '*.webp' -o \
        -iname '*.tif' -o -iname '*.tiff' \
    \) -print0
)

if (( ${#images[@]} == 0 )); then
    printf 'No supported images found in %s\n' "$pictures_dir" >&2
    exit 1
fi

previous_image=
if [[ -f "$state_file" ]]; then
    IFS= read -r previous_image < "$state_file" || true
fi

eligible_images=()
for image in "${images[@]}"; do
    if [[ "$image" != "$previous_image" ]]; then
        eligible_images+=("$image")
    fi
done

if (( ${#eligible_images[@]} == 0 )); then
    printf 'No alternate image available in %s\n' "$pictures_dir" >&2
    exit 1
fi

image=${eligible_images[RANDOM % ${#eligible_images[@]}]}
feh --bg-fill "$image"

temp_file="${state_file}.$$"
printf '%s\n' "$image" > "$temp_file"
mv -f -- "$temp_file" "$state_file"
