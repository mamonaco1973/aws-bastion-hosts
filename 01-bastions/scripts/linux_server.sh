#!/bin/bash
# ==============================================================================
# linux_server.sh — hostname and login banner; no network needed
# ==============================================================================

# No -e on purpose: one failed step must not abort the rest of first boot.
# -x puts every step in the cloud-init log.
set -uxo pipefail

hostnamectl set-hostname linux-server

# /etc/motd is a link to a file update-motd regenerates. Replace the link with
# a plain file so the banner stays.
rm -f /etc/motd
cat > /etc/motd <<'BANNER'

  ============================================================
    LINUX-SERVER  -  private Linux server
    10.0.2.100    -  no public IP, no internet, no SSM
    You can only get here through a bastion host.
  ============================================================

BANNER
