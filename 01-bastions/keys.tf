# ==============================================================================
# keys.tf — EC2 key pairs, public halves only
#
# apply.sh makes the keys with ssh-keygen. The private halves never leave the
# keys/ folder, so they are never in Terraform state. bastion-ssm has no key.
# ==============================================================================

resource "aws_key_pair" "lab" {
  for_each = toset(["bastion-public", "linux-server", "windows-server"])

  key_name   = "aws-bastion-hosts-${each.key}"
  public_key = file("${path.module}/../keys/${each.key}.pub")
}
