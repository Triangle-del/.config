#!/usr/bin/env bash
set -euo pipefail

sudo systemctl start ssh
systemctl is-active --quiet ssh && echo "SSH server is running."
