#!/bin/bash
set -euo pipefail

scripts_dir="$(cd -- "$(dirname -- "$0")" && pwd)"
"$scripts_dir/user-service.sh" restart mpd

ready=0
for attempt in {1..20}; do
    if mpc status >/dev/null 2>&1; then
        ready=1
        break
    fi
    sleep 0.5
done
if [ "$ready" -ne 1 ]; then
    printf 'MPD did not become available after 10 seconds\n' >&2
    mpc status
    exit 1
fi

mpc update --wait

if pgrep -x ncmpcpp >/dev/null 2>&1; then
    pkill -x ncmpcpp
fi

nohup st -e ncmpcpp </dev/null >/dev/null 2>>"$HOME/.config/ncmpcpp/error.log" &
