#!/bin/bash
# ==============================================================================
# demo4-ssm-rdp.sh — RDP to windows-server through the private SSM bastion
#
#   Remote Desktop --> 127.0.0.1:23389 ==Systems Manager==> bastion-ssm
#                  --TCP 3389--> windows-server
#
# It uses a different local port from demo 2, so both can run at once.
# ==============================================================================

set -euo pipefail
source "$(dirname "$0")/lab-common.sh"
load_lab

LOCAL_PORT=23389

rule
echo "Demo 4 - RDP through the PRIVATE SSM bastion"
rule
echo ""
echo "  aws ssm start-session --target ${BASTION_SSM_ID}"
echo "    --document-name AWS-StartPortForwardingSessionToRemoteHost"
echo "    --parameters host=${WINDOWS_IP},portNumber=3389,localPortNumber=${LOCAL_PORT}"

trap ssm_tunnel_stop EXIT
trap 'echo; echo "NOTE: Session ended, tunnel closed."; exit 0' INT TERM

ssm_tunnel_start "${LOCAL_PORT}" "${WINDOWS_IP}" 3389 || die "The SSM tunnel didn't start."
rdp_probe "${LOCAL_PORT}" || die "The tunnel is up, but no RDP service answered. Is Windows still starting?"
rdp_instructions "${LOCAL_PORT}"
wait "${SSM_TUNNEL_PID}"
