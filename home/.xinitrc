#!/bin/sh

setxkbmap -option caps:escape
if [ -f "$HOME/.Xresources" ]; then
	xrdb -merge "$HOME/.Xresources"
fi
picom --config "$HOME/.config/picom/picom.conf" &
"$HOME/.config/scripts/dwm-status.sh" &
"$HOME/.config/scripts/random-wallpaper.sh" -s
exec dwm
