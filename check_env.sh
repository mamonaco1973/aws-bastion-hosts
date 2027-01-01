#!/bin/bash
# ==============================================================================
# check_env.sh — confirm the tools and the AWS login
#
# AWS: whatever the aws CLI is already using (SSO, profile or keys).
# session-manager-plugin is what lets the aws CLI open an SSM tunnel.
# ==============================================================================

set -euo pipefail

cd "$(dirname "$0")"

echo "NOTE: Validating that required commands are found in your PATH."
commands=("aws" "terraform" "session-manager-plugin" "ssh" "ssh-keygen" "curl" "python3")

all_found=true
for cmd in "${commands[@]}"; do
  if ! command -v "$cmd" &> /dev/null; then
    echo "ERROR: $cmd is not found in the current PATH."
    all_found=false
  else
    echo "NOTE: $cmd is found in the current PATH."
  fi
done

if [ "$all_found" = true ]; then
  echo "NOTE: All required commands are available."
else
  echo "ERROR: One or more commands are missing."
  exit 1
fi

# ------------------------------------------------------------------------------
# AWS
# ------------------------------------------------------------------------------

echo "NOTE: Checking AWS cli connection."

if ! aws sts get-caller-identity --query "Account" --output text > /dev/null; then
  echo "ERROR: Failed to connect to AWS. Please check your credentials and environment variables."
  exit 1
fi
echo "NOTE: Successfully logged into AWS."
