#!/usr/bin/env bash
#
# User daemon runner for Silhouette on OpenRC.
# User daemons are managed directly as processes; OpenRC supervises system services.
#
# Usage:
#   user-service.sh restart <service>
#   user-service.sh start <service>
#   user-service.sh stop <service>
#   user-service.sh status <service>
#
# Supported services: hypridle, hyprsunset, mpd
#

set -u

cmd="${1:-}"
service="${2:-}"

scripts_dir="$(cd -- "$(dirname -- "$0")" && pwd)"
if [ -r "$scripts_dir/lib/lib-rust.sh" ]; then
    # shellcheck source=lib/lib-rust.sh
    source "$scripts_dir/lib/lib-rust.sh"
    rust_bin="$scripts_dir/bin/silhouette-tools"
    if rust_tools_usable && [ -n "$cmd" ] && [ -n "$service" ] && [ -x "$rust_bin" ] && "$rust_bin" user-service --help >/dev/null 2>&1; then
        exec "$rust_bin" user-service "$cmd" "$service"
    fi
fi

case "$service" in
    hypridle)
        case "$cmd" in
            restart)
                pkill -x hypridle 2>/dev/null || true
                sleep 0.1
                if command -v hypridle >/dev/null 2>&1; then
                    hypridle & disown
                fi
                ;;
            start)
                if command -v hypridle >/dev/null 2>&1; then
                    pgrep -x hypridle >/dev/null || (hypridle & disown)
                fi
                ;;
            stop)
                pkill -x hypridle 2>/dev/null || true
                ;;
            status)
                pgrep -x hypridle >/dev/null && echo "hypridle is running" || echo "hypridle is stopped"
                ;;
            *)
                echo "usage: user-service.sh <start|stop|restart|status> hypridle" >&2
                exit 1
                ;;
        esac
        ;;

    hyprsunset)
        case "$cmd" in
            restart)
                pkill -x hyprsunset 2>/dev/null || true
                sleep 0.1
                if command -v hyprsunset >/dev/null 2>&1; then
                    hyprsunset & disown
                fi
                ;;
            start)
                if command -v hyprsunset >/dev/null 2>&1; then
                    pgrep -x hyprsunset >/dev/null || (hyprsunset & disown)
                fi
                ;;
            stop)
                pkill -x hyprsunset 2>/dev/null || true
                ;;
            status)
                pgrep -x hyprsunset >/dev/null && echo "hyprsunset is running" || echo "hyprsunset is stopped"
                ;;
            *)
                echo "usage: user-service.sh <start|stop|restart|status> hyprsunset" >&2
                exit 1
                ;;
        esac
        ;;

    mpd)
        cfg="${XDG_CONFIG_HOME:-$HOME/.config}/mpd/mpd.conf"
        case "$cmd" in
            restart)
                pkill -x mpd 2>/dev/null || true
                sleep 0.1
                if command -v mpd >/dev/null 2>&1; then
                    if [ -f "$cfg" ]; then
                        mpd "$cfg" & disown
                    else
                        mpd & disown
                    fi
                fi
                ;;
            start)
                if command -v mpd >/dev/null 2>&1; then
                    if ! pgrep -x mpd >/dev/null; then
                        if [ -f "$cfg" ]; then
                            mpd "$cfg" & disown
                        else
                            mpd & disown
                        fi
                    fi
                fi
                ;;
            stop)
                pkill -9 mpd 2>/dev/null || true
                ;;
            status)
                pgrep -x mpd >/dev/null && echo "mpd is running" || echo "mpd is stopped"
                ;;
            *)
                echo "usage: user-service.sh <start|stop|restart|status> mpd" >&2
                exit 1
                ;;
        esac
        ;;

    *)
        echo "usage: user-service.sh <start|stop|restart|status> <hypridle|hyprsunset|mpd>" >&2
        exit 1
        ;;
esac
