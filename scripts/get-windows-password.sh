#!/bin/bash
# ==============================================================================
# get-windows-password.sh — print the Windows Administrator password
#
# EC2 encrypts the password with the public key of windows-server's key pair.
# The AWS CLI downloads it and decrypts it here with keys/windows-server. It
# goes to the screen only: not to a file, a log or Terraform state.
# ==============================================================================

set -euo pipefail
source "$(dirname "$0")/common.sh"

id=$(tf_out windows_server_id) || true
[[ -n "${id:-}" ]] || die "No Terraform outputs. Run ./deploy.sh first."

# A new Windows instance takes a few minutes to publish its password.
for _ in $(seq 1 40); do
  password=$(aws ec2 get-password-data --instance-id "${id}" \
    --priv-launch-key "${KEYS}/windows-server" --query PasswordData --output text)
  if [[ -n "${password}" && "${password}" != None ]]; then
    printf '%s\n' "${password}"
    exit 0
  fi
  echo "NOTE: Windows hasn't published its password yet. Trying again in 15 seconds." >&2
  sleep 15
done
die "No password after 10 minutes."
