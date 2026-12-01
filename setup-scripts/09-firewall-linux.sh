#!/usr/bin/env bash
# ufw: deny incoming, allow outgoing, plus Transmission's peer port
source "$(dirname "$0")/utilities.sh"
only_on linux

apt_install ufw

# Default policies, set explicitly rather than trusting the package's defaults.
# /etc/default/ufw is world-readable, and holds them whether or not the firewall is on.
UFW_DEFAULTS=/etc/default/ufw
if ! grep -qx 'DEFAULT_INPUT_POLICY="DROP"' "$UFW_DEFAULTS"; then
  say "Setting the firewall to deny incoming connections by default"
  quietly sudo ufw default deny incoming
fi
if ! grep -qx 'DEFAULT_OUTPUT_POLICY="ACCEPT"' "$UFW_DEFAULTS"; then
  say "Setting the firewall to allow outgoing connections by default"
  quietly sudo ufw default allow outgoing
fi

# Transmission's peer port, so other peers can connect and seeding works.
# `ufw show added` lists rules whether or not the firewall is on yet.
# (grep without -q: under pipefail, -q stopping early can fail the pipeline with SIGPIPE)
if ! sudo ufw show added | grep -F 'ufw allow 51413' >/dev/null; then
  say "Allowing Transmission's peer port (51413) through the firewall"
  sudo ufw allow 51413 comment 'Transmission peer port'
fi
if ! sudo ufw status | grep '^Status: active' >/dev/null; then
  say "Enabling firewall"
  sudo ufw enable  # not quietly: over SSH it asks for confirmation, on stdout
fi
