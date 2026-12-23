#!/bin/sh

setxkbmap -option caps:escape
if [ -f "$HOME/.Xresources" ]; then
	xrdb -merge "$HOME/.Xresources"
fi
wait_for_audio() {
	attempt=0
	while [ "$attempt" -lt 25 ]; do
		"$@" >/dev/null 2>&1 && return 0
		sleep 0.2
		attempt=$((attempt + 1))
	done
	return 1
}
if command -v pipewire >/dev/null 2>&1 &&
	command -v wireplumber >/dev/null 2>&1 &&
	command -v pipewire-pulse >/dev/null 2>&1; then
	if ! pgrep -x pipewire >/dev/null 2>&1; then
		pipewire &
	fi
	if command -v wpctl >/dev/null 2>&1 &&
		! wait_for_audio wpctl status; then
		printf '%s\n' "PipeWire did not become ready; volume control may be unavailable." >&2
	fi
	if ! pgrep -x wireplumber >/dev/null 2>&1; then
		wireplumber &
	fi
	if ! pgrep -x pipewire-pulse >/dev/null 2>&1; then
		pipewire-pulse &
	fi
	if command -v pactl >/dev/null 2>&1 &&
		! wait_for_audio pactl info; then
		printf '%s\n' "PipeWire PulseAudio service did not become ready; volume control may be unavailable." >&2
	fi
fi
picom --config "$HOME/.config/picom/picom.conf" &
"$HOME/.config/scripts/dwm-status.sh" &
"$HOME/.local/state/.fehbg" &
exec dwm
