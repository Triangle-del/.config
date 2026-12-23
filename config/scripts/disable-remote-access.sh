#!/usr/bin/env bash
set -euo pipefail

die() {
    printf 'disable-remote-access.sh: %s\n' "$*" >&2
    exit 1
}

config_file="${WOL_CONFIG_FILE:-$HOME/.config/remote-access.conf}"
if [[ -r "$config_file" ]]; then
    source "$config_file"
fi

state_file="${XDG_STATE_HOME:-$HOME/.local/state}/remote-access/ssh-lan-cidr"
connection="${WOL_NM_CONNECTION:-}"
wake_file="/sys/class/net/wlp4s0/device/power/wakeup"
inhibit_service=closed-lid-ssh-inhibit

sudo -v

sudo rc-service "$inhibit_service" stop
sudo rc-update del "$inhibit_service" default
sudo rc-service sshd stop
sudo rc-update del sshd default
if [[ -z "$connection" ]]; then
    connection="$(nmcli -g GENERAL.CONNECTION device show wlp4s0)"
fi
[[ -n "$connection" && "$connection" != "--" ]] || die "Cannot identify the active Wi-Fi connection."
sudo nmcli connection modify "$connection" 802-11-wireless.wake-on-wlan ignore

if [[ -e "$wake_file" ]]; then
    sudo sh -c 'printf "disabled\n" > "$1"' sh "$wake_file"
else
    printf 'Wi-Fi wake control not found at %s; NetworkManager wake-on-WLAN is disabled.\n' "$wake_file" >&2
fi

lan_cidr=""
if [[ -r "$state_file" ]]; then
    IFS= read -r lan_cidr < "$state_file" || true
fi

if [[ -z "$lan_cidr" ]]; then
    interface="$(ip -4 route show default | awk 'NR == 1 { print $5 }')"
    address="$(ip -4 -o addr show dev "$interface" scope global | awk 'NR == 1 { print $4 }')"
    [[ -n "$address" ]] || die "Cannot determine the LAN subnet to check for an SSH firewall rule."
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
    raise SystemExit("Refusing to inspect firewall rules for a non-private or overly broad subnet.")
print(network)
PY
)" || exit 1
fi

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

printf 'Remote access disabled: SSH stopped/disabled, Wi-Fi wake disabled, lid-close inhibitor stopped/disabled.\n'
