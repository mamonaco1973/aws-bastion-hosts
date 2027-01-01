#!/bin/bash
# ==============================================================================
# demo1-public-ssh.sh — SSH to linux-server through the public bastion
#
#   you --SSH--> bastion-public --TCP 22--> linux-server
#
# ProxyJump logs in to both machines from here, with a different local key for
# each. No private key is ever copied to the bastion.
#
#   ./demo1-public-ssh.sh              evidence, then a shell on linux-server
#   ./demo1-public-ssh.sh --no-shell   evidence only
# ==============================================================================

set -euo pipefail
source "$(dirname "$0")/lab-common.sh"
load_lab

rule
echo "Demo 1 - SSH through the PUBLIC bastion (ProxyJump)"
rule
echo ""
echo "  ssh -J bastion-public (${BASTION_EIP}) linux-server (${LINUX_IP})"
echo ""

# ssh -v names the key each machine accepted.
echo "Two logins, two local keys:"
echo ""
log=$(ssh -v -F "${SSH_CONFIG}" linux-server true 2>&1) || { echo "${log}" >&2; die "SSH failed."; }
grep -E 'Server accepts key|^Authenticated to' <<< "${log}" | tr -d '\r' \
  | sed -e 's/^debug1: //' -e "s#${ROOT}/##" -e 's/ explicit$//' -e 's/^/  /'
echo ""

ssh -F "${SSH_CONFIG}" linux-server "${IDENTITY_CMDS}" | show_identity
echo ""

[[ "${1:-}" == --no-shell ]] && exit 0
echo "Opening a shell on linux-server. Type exit to leave."
ssh -F "${SSH_CONFIG}" linux-server
