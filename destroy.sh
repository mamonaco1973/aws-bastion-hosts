#!/bin/bash
# ==============================================================================
# destroy.sh — tear down the bastion host lab
#
# Terraform owns everything the lab built, the Elastic IP and the VPC endpoints
# included. A last check looks for anything tagged Lab=aws-bastion-hosts that
# is still there. Then the generated SSH keys go too.
# ==============================================================================

set -euo pipefail

cd "$(dirname "$0")"
./check_env.sh > /dev/null
source ./lab-common.sh

echo "NOTE: Destroying the bastion host lab."

# Terraform still reads the public keys and this variable to plan a destroy.
ensure_keys
export TF_VAR_admin_cidr="192.0.2.1/32"

cd 01-bastions
terraform init
terraform destroy -auto-approve
cd ..

# ==============================================================================
# VERIFY
# ==============================================================================

echo "NOTE: Checking for anything the lab left behind."

tag="Name=tag:Lab,Values=aws-bastion-hosts"

left=$(
  {
    aws ec2 describe-instances --filters "${tag}" \
      "Name=instance-state-name,Values=pending,running,stopping,stopped" \
      --query "Reservations[].Instances[].InstanceId" --output text
    aws ec2 describe-addresses --filters "${tag}" --query "Addresses[].AllocationId" --output text
    aws ec2 describe-vpc-endpoints --filters "${tag}" \
      --query "VpcEndpoints[?State!='deleted'].VpcEndpointId" --output text
    aws ec2 describe-volumes --filters "${tag}" --query "Volumes[].VolumeId" --output text
    aws ec2 describe-key-pairs --filters "${tag}" --query "KeyPairs[].KeyName" --output text
    aws ec2 describe-security-groups --filters "${tag}" --query "SecurityGroups[].GroupId" --output text
    aws ec2 describe-vpcs --filters "${tag}" --query "Vpcs[].VpcId" --output text
    aws iam list-roles --query "Roles[?RoleName=='aws-bastion-hosts-ssm-role'].RoleName" --output text
    aws iam list-instance-profiles --query \
      "InstanceProfiles[?InstanceProfileName=='aws-bastion-hosts-ssm-profile'].InstanceProfileName" \
      --output text
  } | tr '\t' '\n' | sed '/^$/d'
)

if [[ -n "${left}" ]]; then
  echo "ERROR: Still present:"
  sed 's/^/       /' <<< "${left}"
  exit 1
fi

rm -rf keys
echo "NOTE: Nothing left in AWS. The lab's SSH keys are deleted."
echo "NOTE: Teardown complete."
