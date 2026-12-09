#!/bin/bash

ASCII_MODE=0
if [[ "${1-}" == "--ascii" ]]; then
    ASCII_MODE=1
elif (( $# > 0 )); then
    printf 'Usage: %s [--ascii]\n' "$0" >&2
    exit 2
fi

PREV_TOTAL=
PREV_IDLE=

while true; do
    DATE=$(date '+%b %-d (%a)')
    TIME=$(date '+%I:%M %p')
    read -r _ CPU_USER CPU_NICE CPU_SYSTEM IDLE IOWAIT IRQ SOFTIRQ STEAL _ < /proc/stat
    TOTAL=$((CPU_USER + CPU_NICE + CPU_SYSTEM + IDLE + IOWAIT + IRQ + SOFTIRQ + STEAL))
    IDLE_TOTAL=$((IDLE + IOWAIT))
    CPU=0
    if [[ -n "$PREV_TOTAL" ]]; then
        DELTA_TOTAL=$((TOTAL - PREV_TOTAL))
        if (( DELTA_TOTAL > 0 )); then
            CPU=$(((DELTA_TOTAL - (IDLE_TOTAL - PREV_IDLE)) * 100 / DELTA_TOTAL))
        fi
    fi
    PREV_TOTAL=$TOTAL
    PREV_IDLE=$IDLE_TOTAL

    MEM=$(awk '/^MemTotal:/ { total = $2 } /^MemAvailable:/ { available = $2 } END { if (total > 0) printf "%d", (total - available) * 100 / total }' /proc/meminfo)

    BATTERY=$(for battery in /sys/class/power_supply/BAT*; do
        if [ -r "$battery/capacity" ]; then
            cat "$battery/capacity"
            break
        fi
    done)
    [ -n "$BATTERY" ] || BATTERY=--
    if [[ "$BATTERY" =~ ^[0-9]+$ ]]; then
        BATTERY_VALUE="${BATTERY}%"
    else
        BATTERY_VALUE=--
    fi

    VOLUME=$(pactl get-sink-volume @DEFAULT_SINK@ 2>/dev/null | grep -o -E '[0-9]+%' | head -n1 | tr -d '%')
    [ -n "$VOLUME" ] || VOLUME=--
    if [[ "$VOLUME" =~ ^[0-9]+$ ]]; then
        VOLUME_VALUE="${VOLUME}%"
    else
        VOLUME_VALUE=--
    fi

    if [[ "$BATTERY" =~ ^[0-9]+$ ]]; then
        if (( BATTERY <= 10 )); then
            BATTERY_ICON=󰁺
        elif (( BATTERY <= 20 )); then
            BATTERY_ICON=󰁻
        elif (( BATTERY <= 30 )); then
            BATTERY_ICON=󰁼
        elif (( BATTERY <= 40 )); then
            BATTERY_ICON=󰁽
        elif (( BATTERY <= 50 )); then
            BATTERY_ICON=󰁾
        elif (( BATTERY <= 70 )); then
            BATTERY_ICON=󰂀
        elif (( BATTERY <= 90 )); then
            BATTERY_ICON=󰂁
        else
            BATTERY_ICON=󰁹
        fi
    else
        BATTERY_ICON=󰁺
    fi

    if (( ASCII_MODE )); then
        xsetroot -name " [$BATTERY_ICON $BATTERY_VALUE] [󰃭 $DATE] [$TIME] "
    else
        xsetroot -name " CPU ${CPU}% | MEM ${MEM}% | BAT ${BATTERY_VALUE} | VOL ${VOLUME_VALUE} | $DATE | $TIME"
    fi

    sleep 1
done
