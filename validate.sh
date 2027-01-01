#!/bin/bash
# ==============================================================================
# validate.sh — prove both bastions, end to end
#
# Every check runs even if an earlier one fails, then a summary. The RDP checks
# are TCP connectivity only: they complete the first step of the RDP handshake
# with Windows through each tunnel. They do not log in to a desktop.
#
# On a fresh build this waits for the instances to finish booting.
# ==============================================================================

set -uo pipefail

cd "$(dirname "$0")"
source ./lab-common.sh
load_lab

N=0
FAILED=0
step() { N=$((N + 1)); printf '%2d. %-54s' "${N}" "$1"; }
pass() { echo "PASS${1:+  $1}"; }
fail() { echo "FAIL${1:+  $1}"; FAILED=$((FAILED + 1)); }
yn()   { [[ "$1" == 0 ]] && echo "works" || echo "FAILED"; }

trap 'ssm_tunnel_stop; ssh_tunnel_stop' EXIT
trap 'exit 130' INT TERM

IDS=("${BASTION_PUBLIC_ID}" "${BASTION_SSM_ID}" "${LINUX_ID}" "${WINDOWS_ID}")

echo ""
rule
echo "AWS Bastion Hosts Lab - Validation Output"
rule
echo ""

# ==============================================================================
# The build
# ==============================================================================

step "All four instances running, status checks ok"
healthy=0
for _ in $(seq 1 60); do
  healthy=$(aws ec2 describe-instance-status --instance-ids "${IDS[@]}" --query \
    "length(InstanceStatuses[?InstanceState.Name=='running' && InstanceStatus.Status=='ok' && SystemStatus.Status=='ok'])" \
    --output text)
  [[ "${healthy}" == 4 ]] && break
  sleep 10
done
[[ "${healthy}" == 4 ]] && pass "(4 of 4)" || fail "(${healthy} of 4)"

step "Only bastion-public has a public IP"
public=$(aws ec2 describe-instances --instance-ids "${IDS[@]}" --output text --query \
  "Reservations[].Instances[?PublicIpAddress].[Tags[?Key=='Name'].Value | [0]]" | xargs)
[[ "${public}" == bastion-public ]] && pass || fail "(${public:-none})"

step "bastion-ssm has zero inbound security group rules"
sgs=$(aws ec2 describe-instances --instance-ids "${BASTION_SSM_ID}" \
  --query "Reservations[].Instances[].SecurityGroups[].GroupId" --output text)
# shellcheck disable=SC2086
inbound=$(aws ec2 describe-security-groups --group-ids ${sgs} \
  --query "length(SecurityGroups[].IpPermissions[])" --output text)
[[ "${inbound}" == 0 ]] && pass "(${inbound} rules)" || fail "(${inbound} rules)"

step "bastion-ssm is online in Systems Manager"
ping=""
for _ in $(seq 1 30); do
  read -r ping agent <<< "$(aws ssm describe-instance-information \
    --filters "Key=InstanceIds,Values=${BASTION_SSM_ID}" \
    --query "InstanceInformationList[0].[PingStatus, AgentVersion]" --output text)"
  [[ "${ping}" == Online ]] && break
  sleep 10
done
[[ "${ping}" == Online ]] && pass "(agent ${agent})" || fail "(${ping})"

step "The other three are not managed by Systems Manager"
managed=$(aws ssm describe-instance-information \
  --filters "Key=InstanceIds,Values=${BASTION_PUBLIC_ID},${LINUX_ID},${WINDOWS_ID}" \
  --query "length(InstanceInformationList)" --output text)
[[ "${managed}" == 0 ]] && pass || fail "(${managed} registered)"

# ------------------------------------------------------------------------------
# Look inside bastion-ssm with Run Command: there is no SSH to log in with.
# ------------------------------------------------------------------------------

inside=""
cmd=$(aws ssm send-command --instance-ids "${BASTION_SSM_ID}" --document-name AWS-RunShellScript \
  --parameters '{"commands":["echo active=$(systemctl is-active sshd)","echo enabled=$(systemctl is-enabled sshd)","echo listeners=$(ss -Hltn sport = :22 | wc -l)","echo internet=$(curl -s -o /dev/null -m 5 https://checkip.amazonaws.com && echo yes || echo no)"]}' \
  --query Command.CommandId --output text)
for _ in $(seq 1 30); do
  sleep 2
  read -r status <<< "$(aws ssm get-command-invocation --command-id "${cmd}" \
    --instance-id "${BASTION_SSM_ID}" --query Status --output text 2>/dev/null)"
  [[ "${status}" == Success || "${status}" == Failed ]] && break
done
inside=$(aws ssm get-command-invocation --command-id "${cmd}" --instance-id "${BASTION_SSM_ID}" \
  --query StandardOutputContent --output text 2>/dev/null)
get() { sed -n "s/^$1=//p" <<< "${inside}"; }

step "SSH daemon on bastion-ssm is stopped and disabled"
[[ "$(get active)" == inactive && "$(get enabled)" =~ ^(disabled|masked)$ && "$(get listeners)" == 0 ]] \
  && pass "($(get active), $(get enabled))" || fail "($(get active), $(get enabled))"

step "bastion-ssm can't reach the internet"
[[ "$(get internet)" == no ]] && pass || fail "($(get internet))"

step "Both VPC endpoints are available"
# shellcheck disable=SC2016
endpoints=$(aws ec2 describe-vpc-endpoints --filters "Name=vpc-id,Values=$(tf_out vpc_id)" \
  --query 'length(VpcEndpoints[?State==`available`])' --output text)
[[ "${endpoints}" == 2 ]] && pass "(ssm, ssmmessages)" || fail "(${endpoints} of 2)"

step "Private subnet has no internet route, VPC has no NAT"
routes=$(aws ec2 describe-route-tables \
  --filters "Name=association.subnet-id,Values=$(tf_out private_subnet_id)" \
  --query "RouteTables[].Routes[].[DestinationCidrBlock, GatewayId]" --output text)
nats=$(aws ec2 describe-nat-gateways --filter "Name=vpc-id,Values=$(tf_out vpc_id)" \
  "Name=state,Values=pending,available" --query "length(NatGateways)" --output text)
[[ "${routes}" == "10.0.0.0/16"$'\t'"local" && "${nats}" == 0 ]] \
  && pass "(local route only)" || fail "(${routes}; NAT: ${nats})"

# ==============================================================================
# SSH through each bastion
# ==============================================================================

ssh_run() {  # host; retries while a new instance boots
  local out _
  for _ in $(seq 1 12); do
    out=$(ssh -F "${SSH_CONFIG}" -o BatchMode=yes "$1" "${IDENTITY_CMDS}") \
      && { echo "${out}"; return 0; }
    sleep 5
  done
  return 1
}

seen_by() { sed -n 4p <<< "$1" | cut -d' ' -f1; }

step "SSH to linux-server through bastion-public"
via_public=$(ssh_run linux-server); ssh1=$?
[[ "${ssh1}" == 0 && "$(head -1 <<< "${via_public}")" == linux-server ]] && pass || { ssh1=1; fail; }

step "SSH to linux-server through bastion-ssm"
ssm_tunnel_start 2222 "${LINUX_IP}" 22 && via_ssm=$(ssh_run linux-server-ssm); ssh2=$?
ssm_tunnel_stop
[[ "${ssh2}" == 0 && "$(head -1 <<< "${via_ssm:-}")" == linux-server ]] && pass || { ssh2=1; fail; }

step "linux-server saw two different bastion addresses"
src1=$(seen_by "${via_public}"); src2=$(seen_by "${via_ssm:-}")
[[ "${src1}" == "${BASTION_PUBLIC_IP}" && "${src2}" == "${BASTION_SSM_IP}" ]] \
  && pass "(${src1}, ${src2})" || fail "(${src1:-none}, ${src2:-none})"

# ==============================================================================
# RDP through each bastion, both tunnels open at once
# ==============================================================================

rdp_retry() {  # Windows restarts once on its first boot
  local _
  for _ in $(seq 1 40); do
    rdp_probe "$1" && return 0
    sleep 10
  done
  return 1
}

ssh_tunnel_start 13389 "${WINDOWS_IP}" 3389; up1=$?
ssm_tunnel_start 23389 "${WINDOWS_IP}" 3389; up2=$?

step "RDP TCP connectivity through bastion-public"
[[ "${up1}" == 0 ]] && rdp_retry 13389; rdp1=$?
[[ "${rdp1}" == 0 ]] && pass "(127.0.0.1:13389)" || fail

step "RDP TCP connectivity through bastion-ssm"
[[ "${up2}" == 0 ]] && rdp_retry 23389; rdp2=$?
[[ "${rdp2}" == 0 ]] && pass "(127.0.0.1:23389)" || fail

step "Both RDP tunnels open at once, on localhost only"
listening=$( { listeners 13389; listeners 23389; } | sort | xargs)
[[ "${listening}" == "127.0.0.1:13389 127.0.0.1:23389" ]] && pass || fail "(${listening:-none})"

ssm_tunnel_stop
ssh_tunnel_stop

# ==============================================================================
# What linux-server saw
# ==============================================================================

echo ""
echo "Through bastion-public:"
show_identity <<< "${via_public}"
echo ""
echo "Through bastion-ssm:"
show_identity <<< "${via_ssm:-}"

# ==============================================================================
# The point of the lab. Every value here is read from AWS or measured above.
# ==============================================================================

describe() {  # instance-id JMESPath
  aws ec2 describe-instances --instance-ids "$1" --query "Reservations[0].Instances[0].$2" --output text
}
default_route() {  # instance-id: where 0.0.0.0/0 goes from its subnet
  local r
  r=$(aws ec2 describe-route-tables \
    --filters "Name=association.subnet-id,Values=$(describe "$1" SubnetId)" \
    --query "RouteTables[].Routes[?DestinationCidrBlock=='0.0.0.0/0'].GatewayId" --output text)
  [[ -n "${r}" ]] && echo yes || echo none
}
none() { [[ "$1" == None ]] && echo none || echo "${2:-$1}"; }

pub_in=$(aws ec2 describe-security-groups --group-ids \
  "$(describe "${BASTION_PUBLIC_ID}" 'SecurityGroups[0].GroupId')" \
  --query "length(SecurityGroups[].IpPermissions[])" --output text)
pub_sshd=$(ssh -F "${SSH_CONFIG}" -o BatchMode=yes bastion-public systemctl is-active sshd)

echo ""
row() { printf '  %-30s%-20s%s\n' "$1" "$2" "$3"; }
row "" "bastion-public" "bastion-ssm"
row "----------------------------" "------------------" "------------------"
row "Public IP address"      "$(none "$(describe "${BASTION_PUBLIC_ID}" PublicIpAddress)")" "$(none "$(describe "${BASTION_SSM_ID}" PublicIpAddress)")"
row "Inbound SG rules"       "${pub_in}" "${inbound}"
row "EC2 SSH key pair"       "$(none "$(describe "${BASTION_PUBLIC_ID}" KeyName)" yes)" "$(none "$(describe "${BASTION_SSM_ID}" KeyName)" yes)"
row "SSH daemon"             "${pub_sshd}" "$(get active)"
row "Internet gateway route" "$(default_route "${BASTION_PUBLIC_ID}")" "$(default_route "${BASTION_SSM_ID}")"
row "NAT gateway"            "none" "$([[ "${nats}" == 0 ]] && echo none || echo "${nats}")"
row "SSH to linux-server"    "$(yn "${ssh1}")" "$(yn "${ssh2}")"
row "RDP port, windows-server" "$(yn "${rdp1}")" "$(yn "${rdp2}")"

echo ""
echo "RDP here means Windows answered the RDP handshake through the tunnel, not that"
echo "anyone logged in. For a desktop, run demo2 or demo4 and connect."
echo ""

rule
if [[ "${FAILED}" == 0 ]]; then
  echo "PASS: all ${N} checks passed."
else
  echo "FAIL: ${FAILED} of ${N} checks failed."
fi
rule
[[ "${FAILED}" == 0 ]]
