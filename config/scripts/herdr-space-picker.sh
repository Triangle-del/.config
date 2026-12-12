#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/fzf-themes.sh"

show_help() {
	cat <<'EOF'
Usage: herdr-space-picker.sh OUTPUT_FILE [INPUT_FILE]

Interactive fzf picker used by Herdr workflow to choose a folder/space location.

Arguments:
  OUTPUT_FILE   Path to write the selected entry to (script writes to OUTPUT_FILE.tmp then moves it)
  INPUT_FILE    Optional file with choices (one per line). If omitted, choices are:
                ".config/" plus the list from tmux-session-dispensary.sh --list

Options:
  -h, --help    Show this help and exit

Behavior:
  - Uses fzf (interactive). Cancel (Esc/Ctrl-C) results in an empty selection.
  - After writing OUTPUT_FILE, signals Herdr via: herdr-app do workflow.location-finished
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
	show_help
	exit 0
fi

if [[ $# -lt 1 ]]; then
	printf 'Usage: %s OUTPUT_FILE [INPUT_FILE]\n' "${0##*/}" >&2
	printf "Try '%s --help' for more information.\n" "${0##*/}" >&2
	exit 2
fi

output_file="$1"
input_file="${2:-}"

pick_status=0
if [[ -n "$input_file" ]]; then
	selected="$(fzf "${FZF_THEME_SESSION[@]}" --prompt='herdr location > ' --header='Pick a location' < "$input_file")" || pick_status=$?
else
	selected="$( { printf '%s\n' ".config/"; "$script_dir/tmux-session-dispensary.sh" --list; } |
		fzf "${FZF_THEME_SESSION[@]}" --prompt='herdr location > ' --header='Pick a location (Esc to cancel)') " || pick_status=$?
fi

case "$pick_status" in
	0)
		;;
	1|130)
		selected=""
		;;
	*)
		exit "$pick_status"
		;;
esac

printf '%s' "$selected" > "$output_file.tmp"
mv "$output_file.tmp" "$output_file"
herdr-app do workflow.location-finished >/dev/null
while :; do sleep 60; done
