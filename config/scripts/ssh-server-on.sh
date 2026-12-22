#!/usr/bin/env bash
set -euo pipefail

interface="$(ip -4 route show default | awk 'NR == 1 { print $5 }')"
[[ -n "$interface" ]] || {
    echo "No active IPv4 network interface found." >&2
    exit 1
}

address="$(ip -4 -o addr show dev "$interface" scope global | awk 'NR == 1 { print $4 }')"
[[ -n "$address" ]] || {
    echo "No IPv4 address found on $interface." >&2
    exit 1
}

lan_cidr="$(python3 - "$address" <<'PY'
import ipaddress
import sys

network = ipaddress.ip_interface(sys.argv[1]).network
private_networks = (
    ipaddress.ip_network("10.0.0.0/8"),
    ipaddress.ip_network("172.16.0.0/12"),
    ipaddress.ip_network("192.168.0.0/16"),
)
if network.prefixlen < 16 or not any(network.subnet_of(private) for private in private_networks):
    raise SystemExit("Refusing to allow SSH from a non-private or overly broad network.")
print(network)
PY
)" || exit 1

state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/remote-access"
mkdir -p "$state_dir"
chmod 700 "$state_dir"
printf '%s\n' "$lan_cidr" > "$state_dir/ssh-lan-cidr"
chmod 600 "$state_dir/ssh-lan-cidr"

sudo ufw allow from "$lan_cidr" to any port 22 proto tcp
sudo systemctl start ssh
systemctl is-active --quiet ssh && echo "SSH server is running; firewall allows TCP/22 only from $lan_cidr."
