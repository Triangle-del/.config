#!/usr/bin/env bash

FZF_THEME_BASE=(
    --color=bw
    --height=100%
    --margin=0,0,0,0
    --layout=reverse
    --info=hidden
)

FZF_THEME_SESSION=("${FZF_THEME_BASE[@]}" --scheme=path)
