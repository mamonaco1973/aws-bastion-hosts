#!/bin/bash
# ==============================================================================
# lab-common.sh — shared by every script; sourced, never run
#
#   tf_out NAME            one Terraform output
#   load_lab               all the outputs the demos need, plus the SSH config
#   ensure_keys            make the three SSH key pairs if they don't exist
#   ssh_tunnel_start/stop  port forward through bastion-public
#   ssm_tunnel_start/stop  port forward through bastion-ssm
#   rdp_probe PORT         does a real RDP service answer on this local port?
# ==============================================================================

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TF_DIR="${ROOT}/01-bastions"
KEYS="${ROOT}/keys"
SSH_CONFIG="${KEYS}/ssh_config"

export AWS_PAGER=""
export AWS_REGION=us-east-1
export AWS_DEFAULT_REGION=us-east-1

die()  { echo "ERROR: $*" >&2; exit 1; }
note() { echo "NOTE: $*"; }
rule() { echo "============================================================"; }

# Terraform takes a few seconds per call, so read every output once and keep it.
TF_OUTPUTS=""
read_outputs() {
  [[ -n "${TF_OUTPUTS}" ]] || TF_OUTPUTS=$(terraform -chdir="${TF_DIR}" output -no-color 2>/dev/null) || true
}
tf_out() { read_outputs; sed -n "s/^$1 = \"\(.*\)\"\$/\1/p" <<< "${TF_OUTPUTS}"; }

# ==============================================================================
# Keys
# ==============================================================================
#
# One pair per machine that takes a key. Windows password decryption only works
# with RSA in PEM form; the two Linux machines get ed25519.
# ==============================================================================

ensure_keys() {
  mkdir -p "${KEYS}"
  chmod 700 "${KEYS}"
  local k
  for k in bastion-public linux-server windows-server; do
    [[ -f "${KEYS}/${k}" && -f "${KEYS}/${k}.pub" ]] && continue
    if [[ "${k}" == windows-server ]]; then
      ssh-keygen -q -t rsa -b 2048 -m PEM -N "" -C "${k}" -f "${KEYS}/${k}"
    else
      ssh-keygen -q -t ed25519 -N "" -C "${k}" -f "${KEYS}/${k}"
    fi
    note "Generated keys/${k} (private, stays here) and keys/${k}.pub"
  done
}

# ==============================================================================
# Lab details and SSH config
# ==============================================================================
#
# HostKeyAlias is the instance id. linux-server and linux-server-ssm share one,
# so ssh checks the same host key on both paths: proof that both bastions lead
# to the same machine.
# ==============================================================================

load_lab() {
  read_outputs
  BASTION_SSM_ID=$(tf_out bastion_ssm_id) || true
  [[ -n "${BASTION_SSM_ID:-}" ]] || die "No Terraform outputs. Run ./apply.sh first."
  BASTION_PUBLIC_ID=$(tf_out bastion_public_id)
  BASTION_EIP=$(tf_out bastion_public_eip)
  BASTION_PUBLIC_IP=$(tf_out bastion_public_ip)
  BASTION_SSM_IP=$(tf_out bastion_ssm_ip)
  LINUX_ID=$(tf_out linux_server_id)
  LINUX_IP=$(tf_out linux_server_ip)
  WINDOWS_ID=$(tf_out windows_server_id)
  WINDOWS_IP=$(tf_out windows_server_ip)

  # Written aside and moved into place: two demos can start at the same time.
  local tmp
  tmp=$(mktemp "${KEYS}/ssh_config.XXXXXX")
  cat > "${tmp}" <<CONFIG
# Generated from Terraform outputs by lab-common.sh. Don't edit.

Host bastion-public
  HostName ${BASTION_EIP}
  IdentityFile "${KEYS}/bastion-public"
  HostKeyAlias ${BASTION_PUBLIC_ID}

Host linux-server
  HostName ${LINUX_IP}
  IdentityFile "${KEYS}/linux-server"
  HostKeyAlias ${LINUX_ID}
  ProxyJump bastion-public

Host linux-server-ssm
  HostName 127.0.0.1
  Port 2222
  IdentityFile "${KEYS}/linux-server"
  HostKeyAlias ${LINUX_ID}

Host *
  User ec2-user
  LogLevel ERROR
  IdentitiesOnly yes
  IdentityAgent none
  ForwardAgent no
  StrictHostKeyChecking accept-new
  UserKnownHostsFile "${KEYS}/known_hosts"
  ConnectTimeout 10
  ServerAliveInterval 30
  # Amazon Linux 2023's sshd has no post-quantum key exchange yet, and OpenSSH
  # 10 warns about that on every connection. Older clients don't know the
  # option, hence IgnoreUnknown.
  IgnoreUnknown WarnWeakCrypto
  WarnWeakCrypto no
CONFIG
  mv "${tmp}" "${SSH_CONFIG}"
}

# The four commands both SSH demos run on linux-server.
IDENTITY_CMDS='hostname; hostname -I; whoami; echo "$SSH_CONNECTION"'

show_identity() {  # stdin: the output of IDENTITY_CMDS
  local h i w c
  { read -r h; read -r i; read -r w; read -r c; } || true
  echo "  hostname              ${h}"
  echo "  hostname -I           ${i}"
  echo "  whoami                ${w}"
  echo "  \$SSH_CONNECTION       ${c}"
  echo ""
  echo "  linux-server sees this connection coming from ${c%% *}"
}

# ==============================================================================
# Tunnels. One of each kind per script; both listen on 127.0.0.1 only.
# ==============================================================================

SSH_TUNNEL_PID=""
SSM_TUNNEL_PID=""
SSM_SESSION=""
TUNNEL_LOG=""

port_answers() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }

port_must_be_free() {
  ! port_answers "$1" || die "Local port $1 is already in use. Close the other tunnel first."
}

ssh_tunnel_start() {  # local-port remote-host remote-port
  port_must_be_free "$1"
  ssh -F "${SSH_CONFIG}" -o ExitOnForwardFailure=yes -N \
    -L "127.0.0.1:$1:$2:$3" bastion-public < /dev/null &
  SSH_TUNNEL_PID=$!
  local _
  for _ in $(seq 1 30); do
    kill -0 "${SSH_TUNNEL_PID}" 2>/dev/null || { SSH_TUNNEL_PID=""; return 1; }
    port_answers "$1" && return 0
    sleep 1
  done
  return 1
}

ssh_tunnel_stop() {
  [[ -n "${SSH_TUNNEL_PID}" ]] || return 0
  kill "${SSH_TUNNEL_PID}" 2>/dev/null || true
  wait "${SSH_TUNNEL_PID}" 2>/dev/null || true
  SSH_TUNNEL_PID=""
}

ssm_tunnel_start() {  # local-port remote-host remote-port
  port_must_be_free "$1"
  TUNNEL_LOG=$(mktemp)
  # start-session waits on stdin, so it gets /dev/null in the background.
  aws ssm start-session \
    --target "${BASTION_SSM_ID}" \
    --document-name AWS-StartPortForwardingSessionToRemoteHost \
    --parameters "host=$2,portNumber=$3,localPortNumber=$1" \
    < /dev/null > "${TUNNEL_LOG}" 2>&1 &
  SSM_TUNNEL_PID=$!
  local _
  for _ in $(seq 1 45); do
    SSM_SESSION=$(sed -n 's/^Starting session with SessionId: *\([^ ]*\).*/\1/p' "${TUNNEL_LOG}" | tr -d '\r')
    grep -q 'Waiting for connections' "${TUNNEL_LOG}" && return 0
    kill -0 "${SSM_TUNNEL_PID}" 2>/dev/null || break
    sleep 1
  done
  cat "${TUNNEL_LOG}" >&2
  return 1
}

# Ending the session on AWS's side matters: killing only the local plugin can
# leave it listed as active until it times out.
ssm_tunnel_stop() {
  if [[ -n "${SSM_SESSION}" ]]; then
    aws ssm terminate-session --session-id "${SSM_SESSION}" > /dev/null 2>&1 || true
    SSM_SESSION=""
  fi
  if [[ -n "${SSM_TUNNEL_PID}" ]]; then
    pkill -P "${SSM_TUNNEL_PID}" 2>/dev/null || true
    kill "${SSM_TUNNEL_PID}" 2>/dev/null || true
    wait "${SSM_TUNNEL_PID}" 2>/dev/null || true
    SSM_TUNNEL_PID=""
  fi
  [[ -z "${TUNNEL_LOG}" ]] || rm -f "${TUNNEL_LOG}"
  TUNNEL_LOG=""
}

# ==============================================================================
# RDP
# ==============================================================================
#
# A local tunnel port accepts connections whether or not anything is at the far
# end, so "the port is open" proves nothing. This sends the first packet of the
# RDP handshake (an X.224 Connection Request) and wants a Connection Confirm
# (0xd0) back, which only the Windows server can send. It is not a login.
# ==============================================================================

rdp_probe() {
  python3 - "$1" <<'PY'
import socket, sys
try:
    with socket.create_connection(("127.0.0.1", int(sys.argv[1])), 10) as s:
        s.settimeout(10)
        s.sendall(bytes.fromhex("030000130ee000000000000100080003000000"))
        reply = s.recv(64)
except OSError:
    sys.exit(1)
sys.exit(0 if len(reply) > 5 and reply[0] == 3 and reply[5] == 0xD0 else 1)
PY
}

# Every address this machine is listening on for a port, one per line.
listeners() {
  if command -v ss > /dev/null; then
    ss -Hltn "sport = :$1" | awk '{print $4}'
  else
    lsof -nP -iTCP:"$1" -sTCP:LISTEN | awk 'NR > 1 {print $9}'
  fi
}

rdp_instructions() {  # local-port
  echo ""
  echo "  Tunnel is up:  127.0.0.1:$1  ->  ${WINDOWS_IP}:3389"
  echo ""
  echo "  1. In another terminal, get the password:"
  echo "       ./get_password.sh"
  echo "  2. Open Microsoft Remote Desktop (mstsc on Windows, Windows App on macOS)"
  echo "  3. Computer:   127.0.0.1:$1"
  echo "     User name:  Administrator"
  echo "  4. Accept the certificate warning: the server's certificate is self-signed"
  echo ""
  echo "  Leave this running. Ctrl+C closes the tunnel."
  echo ""
}
