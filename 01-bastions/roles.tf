# ==============================================================================
# roles.tf — the instance profile for bastion-ssm, and only bastion-ssm
#
# The other three instances have no instance profile: the servers are reached
# *through* Systems Manager but are not managed by it.
# ==============================================================================

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "bastion_ssm" {
  name               = "aws-bastion-hosts-ssm-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy_attachment" "bastion_ssm" {
  role       = aws_iam_role.bastion_ssm.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "bastion_ssm" {
  name = "aws-bastion-hosts-ssm-profile"
  role = aws_iam_role.bastion_ssm.name
}
