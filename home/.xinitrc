#!/bin/sh

setxkbmap -option caps:escape
picom --config "$HOME/.config/picom/picom.conf" &
"$HOME/.config/scripts/dwm-status.sh" &
"$HOME/.config/scripts/random-wallpaper.sh" -s
exec dwm
