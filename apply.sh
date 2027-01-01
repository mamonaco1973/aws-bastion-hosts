#!/bin/bash
# ==============================================================================
# apply.sh — build the bastion host lab
#
# 01-bastions: VPC, both bastions, the private Linux and Windows servers, the
#              Systems Manager endpoints, security groups and the SSM role.
#
# Then runs validate.sh, which connects through both bastions from this
# machine. Safe to run again, and worth it if your public IP changes.
# ==============================================================================

set -euo pipefail

cd "$(dirname "$0")"
./check_env.sh
source ./lab-common.sh

start=$(date +%s)

# ==============================================================================
# YOUR ADDRESS AND YOUR KEYS
# ==============================================================================

# Not printed: it is this network's address.
my_ip=$(curl -4 -fsS -m 10 https://checkip.amazonaws.com | tr -d '[:space:]')
[[ "${my_ip}" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "Could not find this machine's public IPv4 address."
export TF_VAR_admin_cidr="${my_ip}/32"
echo "NOTE: Port 22 on bastion-public opens to this machine's IP alone."

ensure_keys

# ==============================================================================
# BUILD
# ==============================================================================

echo "NOTE: Building the VPC, both bastions and the private servers."

cd 01-bastions
terraform init
terraform apply -auto-approve
cd ..

secs=$(( $(date +%s) - start ))
printf 'NOTE: Infrastructure build complete in %dm%02ds.\n' $((secs / 60)) $((secs % 60))

# ==============================================================================
# VALIDATE
# ==============================================================================

./validate.sh
