#!/bin/bash
# ==============================================================================
# deploy.sh — build the bastion host lab, then prove it works
#
#   1. Check the tools and the AWS login.
#   2. Find this machine's public IPv4 address: the only one bastion-public
#      will accept SSH from. Run deploy.sh again if your address changes.
#   3. Generate the SSH keys.
#   4. terraform fmt, validate, plan, apply.
#   5. validate.sh
# ==============================================================================

set -euo pipefail

cd "$(dirname "$0")"
source scripts/common.sh
./prerequisites.sh

start=$(date +%s)

# ==============================================================================
# YOUR ADDRESS AND YOUR KEYS
# ==============================================================================

my_ip=$(curl -4 -fsS -m 10 https://checkip.amazonaws.com | tr -d '[:space:]')
[[ "${my_ip}" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "Could not find this machine's public IPv4 address."
echo "admin_cidr = \"${my_ip}/32\"" > terraform/terraform.tfvars
note "bastion-public will accept SSH from this machine's public address only."

ensure_keys

# ==============================================================================
# BUILD
# ==============================================================================

cd terraform
terraform init
terraform fmt
terraform validate
terraform plan -out=lab.tfplan
terraform apply lab.tfplan
rm -f lab.tfplan
cd ..

secs=$(( $(date +%s) - start ))
printf 'NOTE: Infrastructure build complete in %dm%02ds.\n' $((secs / 60)) $((secs % 60))

# ==============================================================================
# VALIDATE
# ==============================================================================

./validate.sh
