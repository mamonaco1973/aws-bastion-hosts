#!/bin/bash
# ==============================================================================
# bastion_ssm.sh — turn SSH off, make sure SSM Agent is on
#
# Nothing here uses the network: Amazon Linux 2023 ships with SSM Agent.
# ==============================================================================

# No -e on purpose: one failed step must not abort the rest of first boot.
# -x puts every step in the cloud-init log.
set -uxo pipefail

# ------------------------------------------------------------------------------
# No SSH daemon. "mask" stops anything from starting it again by accident.
# ------------------------------------------------------------------------------

systemctl disable --now sshd.service
systemctl mask sshd.service

# ------------------------------------------------------------------------------
# SSM Agent, enabled and running
# ------------------------------------------------------------------------------

systemctl enable --now amazon-ssm-agent

# ------------------------------------------------------------------------------
# Remote host port forwarding needs agent 3.1.1374.0; doing without the
# ec2messages endpoint needs 3.3.40.0. Record the answer in the boot log.
# ------------------------------------------------------------------------------

version=$(rpm -q --qf '%{VERSION}' amazon-ssm-agent)
need=3.3.40.0
if [[ "$(printf '%s\n' "$need" "$version" | sort -V | head -1)" == "$need" ]]; then
  echo "LAB: SSM Agent $version supports remote host port forwarding over ssmmessages"
else
  echo "LAB: ERROR: SSM Agent $version is older than $need"
fi
