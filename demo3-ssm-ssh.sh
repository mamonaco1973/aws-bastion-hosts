#!/bin/bash
# ==============================================================================
# demo3-ssm-ssh.sh — SSH to linux-server through the private SSM bastion
#
#   ssh --> 127.0.0.1:2222 ==Systems Manager==> bastion-ssm
#       --TCP 22--> linux-server
#
# bastion-ssm has no SSH daemon. Its SSM Agent opens an ordinary TCP connection
# to linux-server and passes the bytes along; the SSH login is between this
# machine and linux-server.
#
#   ./demo3-ssm-ssh.sh              evidence, then a shell on linux-server
#   ./demo3-ssm-ssh.sh --no-shell   evidence only
# ==============================================================================

set -euo pipefail
source "$(dirname "$0")/lab-common.sh"
load_lab

LOCAL_PORT=2222

rule
echo "Demo 3 - SSH through the PRIVATE SSM bastion"
rule
echo ""
echo "  aws ssm start-session --target ${BASTION_SSM_ID}"
echo "    --document-name AWS-StartPortForwardingSessionToRemoteHost"
echo "    --parameters host=${LINUX_IP},portNumber=22,localPortNumber=${LOCAL_PORT}"
echo ""

trap ssm_tunnel_stop EXIT
trap 'exit 130' INT TERM

ssm_tunnel_start "${LOCAL_PORT}" "${LINUX_IP}" 22 || die "The SSM tunnel didn't start."
echo "Tunnel is up:  127.0.0.1:${LOCAL_PORT}  ->  ${LINUX_IP}:22"
echo ""
echo "One login, one local key. The bastion has no SSH to log in to:"
echo ""
log=$(ssh -v -F "${SSH_CONFIG}" linux-server-ssm true 2>&1) || { echo "${log}" >&2; die "SSH failed."; }
grep -E 'Server accepts key|^Authenticated to' <<< "${log}" | tr -d '\r' \
  | sed -e 's/^debug1: //' -e "s#${ROOT}/##" -e 's/ explicit$//' -e 's/^/  /'
echo ""

ssh -F "${SSH_CONFIG}" linux-server-ssm "${IDENTITY_CMDS}" | show_identity
echo ""

if [[ "${1:-}" != --no-shell ]]; then
  echo "Opening a shell on linux-server. Type exit to leave."
  ssh -F "${SSH_CONFIG}" linux-server-ssm || true
fi

ssm_tunnel_stop
note "SSM session ended, tunnel closed."
