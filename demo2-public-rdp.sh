#!/bin/bash
# ==============================================================================
# demo2-public-rdp.sh — RDP to windows-server through the public bastion
#
#   Remote Desktop --> 127.0.0.1:13389 ==SSH==> bastion-public
#                  --TCP 3389--> windows-server
# ==============================================================================

set -euo pipefail
source "$(dirname "$0")/lab-common.sh"
load_lab

LOCAL_PORT=13389

rule
echo "Demo 2 - RDP through the PUBLIC bastion (SSH local port forward)"
rule
echo ""
echo "  ssh -N -L 127.0.0.1:${LOCAL_PORT}:${WINDOWS_IP}:3389 bastion-public"

trap ssh_tunnel_stop EXIT
trap 'echo; echo "NOTE: Tunnel closed."; exit 0' INT TERM

ssh_tunnel_start "${LOCAL_PORT}" "${WINDOWS_IP}" 3389 || die "The SSH tunnel didn't start."
rdp_probe "${LOCAL_PORT}" || die "The tunnel is up, but no RDP service answered. Is Windows still starting?"
rdp_instructions "${LOCAL_PORT}"
wait "${SSH_TUNNEL_PID}"
