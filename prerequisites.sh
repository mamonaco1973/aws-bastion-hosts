#!/bin/bash
# ==============================================================================
# prerequisites.sh — confirm the tools, the AWS login and the region
# ==============================================================================

set -euo pipefail

cd "$(dirname "$0")"
source scripts/common.sh

note "Checking for required commands."

missing=0
for cmd in aws terraform session-manager-plugin ssh ssh-keygen curl python3; do
  if command -v "${cmd}" > /dev/null; then
    note "${cmd} found."
  else
    echo "ERROR: ${cmd} is not in your PATH."
    missing=1
  fi
done
[[ "${missing}" == 0 ]] || exit 1

note "Checking the AWS login."
account=$(aws sts get-caller-identity --query Account --output text) \
  || die "Can't reach AWS. Check your credentials."

# Set EXPECTED_ACCOUNT to stop a deploy into the wrong account.
if [[ -n "${EXPECTED_ACCOUNT:-}" && "${account}" != "${EXPECTED_ACCOUNT}" ]]; then
  die "Logged in to ${account}, but EXPECTED_ACCOUNT is ${EXPECTED_ACCOUNT}."
fi
note "AWS account ${account}, region ${AWS_REGION}."
