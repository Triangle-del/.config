#!/usr/bin/env bash
set -euo pipefail

die() {
    printf 'wake-laptop-and-ssh.sh: %s\n' "$*" >&2
    exit 1
}

config_file="${WOL_CONFIG_FILE:-$HOME/.config/remote-access.conf}"
if [[ -r "$config_file" ]]; then
    source "$config_file"
fi

target_mac="${WOL_MAC:-}"
target_host="${WOL_HOST:-}"
target_user="${WOL_USER:-}"
broadcast="${WOL_BROADCAST:-}"
ssh_port="${WOL_SSH_PORT:-22}"

is_private_ipv4() {
    python3 - "$1" <<'PY'
import ipaddress
import sys

try:
    address = ipaddress.ip_address(sys.argv[1])
except ValueError:
    sys.exit(1)
private_networks = (
    ipaddress.ip_network("10.0.0.0/8"),
    ipaddress.ip_network("172.16.0.0/12"),
    ipaddress.ip_network("192.168.0.0/16"),
)
sys.exit(not (address.version == 4 and any(address in network for network in private_networks)))
PY
}

is_local_host() {
    [[ "$1" =~ ^[A-Za-z0-9-]+([.][A-Za-z0-9-]+)*[.]local$ ]] && return 0
    [[ "$1" =~ ^[0-9]+([.][0-9]+){3}$ ]] && is_private_ipv4 "$1"
}

resolve_target_ip() {
    local candidate route interface local_name

    if [[ "$target_host" =~ ^[0-9]+([.][0-9]+){3}$ ]]; then
        candidate="$target_host"
        is_private_ipv4 "$candidate" || return 1
        route="$(ip -4 route get "$candidate" 2>/dev/null | head -n 1 || true)"
        [[ -n "$route" && "$route" != *" via "* && "$route" == *" dev "* ]] || return 1
        printf '%s\n' "$candidate"
        return 0
    fi

    while IFS= read -r candidate; do
        is_private_ipv4 "$candidate" || continue
        route="$(ip -4 route get "$candidate" 2>/dev/null | head -n 1 || true)"
        if [[ -n "$route" && "$route" != *" via "* && "$route" == *" dev "* ]]; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done < <(getent ahostsv4 "$target_host" 2>/dev/null | awk '{ print $1 }' | sort -u)

    local_name="$(hostname -s | tr '[:upper:]' '[:lower:]').local"
    if [[ "${target_host,,}" == "$local_name" ]]; then
        interface="$(ip -4 route show default | awk 'NR == 1 { print $5 }')"
        candidate="$(ip -4 -o addr show dev "$interface" scope global | awk 'NR == 1 { split($4, parts, "/"); print parts[1] }')"
        if [[ -n "$candidate" ]] && is_private_ipv4 "$candidate"; then
            printf '%s\n' "$candidate"
            return 0
        fi
    fi
    return 1
}

[[ -n "$target_mac" ]] || die "Set WOL_MAC in $config_file or the environment."
[[ -n "$target_host" ]] || die "Set WOL_HOST in $config_file or the environment."
[[ -n "$target_user" ]] || die "Set WOL_USER in $config_file or the environment."
[[ -n "$broadcast" ]] || die "Set WOL_BROADCAST in $config_file or the environment."
[[ "$target_mac" =~ ^([[:xdigit:]]{2}:){5}[[:xdigit:]]{2}$ ]] || die "WOL_MAC must be a MAC address."
is_private_ipv4 "$broadcast" || die "WOL_BROADCAST must be an RFC1918 IPv4 address."
is_local_host "$target_host" || die "WOL_HOST must be an RFC1918 IPv4 address or a .local hostname."
[[ "$target_user" =~ ^[A-Za-z_][A-Za-z0-9_.-]*$ ]] || die "WOL_USER is not a valid local username."
[[ "$ssh_port" =~ ^[0-9]+$ ]] && ((ssh_port >= 1 && ssh_port <= 65535)) || die "WOL_SSH_PORT must be between 1 and 65535."

route="$(ip -4 route get "$broadcast" 2>/dev/null | head -n 1)" || die "Cannot find a route to the LAN broadcast."
[[ "$route" == broadcast* && "$route" != *" via "* && "$route" == *" dev "* ]] || die "The broadcast address is not directly connected; refusing to send off-LAN."

python3 - "$target_mac" "$broadcast" <<'PY'
import socket
import sys

mac = bytes.fromhex(sys.argv[1].replace(":", ""))
packet = b"\xff" * 6 + mac * 16
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
    sock.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
    sock.sendto(packet, (sys.argv[2], 9))
print(f"Sent a Wake-on-LAN packet for {sys.argv[1]} to local broadcast {sys.argv[2]}.")
PY

target_ip=""
for _ in {1..60}; do
    target_ip="$(resolve_target_ip || true)"

    if [[ -n "$target_ip" ]] && is_private_ipv4 "$target_ip"; then
        route="$(ip -4 route get "$target_ip" 2>/dev/null | head -n 1 || true)"
        if [[ -n "$route" && "$route" != *" via "* && "$route" == *" dev "* ]] &&
            timeout 2 bash -c 'exec 3<>/dev/tcp/$1/$2' _ "$target_ip" "$ssh_port" >/dev/null 2>&1; then
            exec ssh -4 -p "$ssh_port" -o ConnectTimeout=5 -o "HostKeyAlias=$target_host" "$target_user@$target_ip"
        fi
    fi
    sleep 2
done

die "No local SSH connection became available within 120 seconds."
