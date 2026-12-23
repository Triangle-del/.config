#!/usr/bin/env bash
set -euo pipefail

die() {
    printf 'ssh-server-off.sh: %s\n' "$*" >&2
    exit 1
}

state_file="${XDG_STATE_HOME:-$HOME/.local/state}/remote-access/ssh-lan-cidr"

sudo -v
sudo rc-service sshd stop
sudo rc-update del sshd default

if [[ -r "$state_file" ]]; then
    IFS= read -r lan_cidr < "$state_file" || true
    [[ -n "${lan_cidr:-}" ]] || die "Stored SSH firewall subnet is empty."

    python3 - "$lan_cidr" <<'PY' || die "Stored firewall subnet is invalid or not a narrow private LAN."
import ipaddress
import sys

network = ipaddress.ip_network(sys.argv[1], strict=True)
private_networks = (
    ipaddress.ip_network("10.0.0.0/8"),
    ipaddress.ip_network("172.16.0.0/12"),
    ipaddress.ip_network("192.168.0.0/16"),
)
if network.prefixlen < 16 or not any(network.subnet_of(private) for private in private_networks):
    raise SystemExit(1)
PY

    firewall_status="$(sudo ufw status)"
    if printf '%s\n' "$firewall_status" |
        awk -v cidr="$lan_cidr" '$1 == "22/tcp" && $2 == "ALLOW" && $3 == "IN" && $4 == cidr { found = 1 } END { exit !found }'; then
        sudo ufw --force delete allow from "$lan_cidr" to any port 22 proto tcp
    else
        printf 'No matching TCP/22 allow rule found for %s.\n' "$lan_cidr"
    fi
    rm -- "$state_file"
else
    printf 'No stored SSH LAN subnet; no UFW rule was removed.\n'
fi

echo "SSH server is stopped and disabled at boot. UFW remains enabled."
