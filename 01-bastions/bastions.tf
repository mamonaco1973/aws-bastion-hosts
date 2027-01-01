# ==============================================================================
# bastions.tf — the public SSH bastion and the private SSM bastion
#
# IMDSv2 only, encrypted gp3 disks. A newer AMI doesn't replace a running
# instance (ignore_changes); a fresh build picks it up.
# ==============================================================================

data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

# ------------------------------------------------------------------------------
# bastion-public: the traditional bastion. Stock Amazon Linux 2023 already runs
# sshd with TCP forwarding allowed, so it needs no user data.
# ------------------------------------------------------------------------------

resource "aws_instance" "bastion_public" {
  ami                    = data.aws_ami.al2023.id
  instance_type          = "t3.micro"
  subnet_id              = aws_subnet.public.id
  private_ip             = local.bastion_public_ip
  vpc_security_group_ids = [aws_security_group.bastion_public.id]
  key_name               = aws_key_pair.lab["bastion-public"].key_name

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_type = "gp3"
    encrypted   = true
  }

  tags = { Name = "bastion-public" }

  lifecycle {
    ignore_changes = [ami]
  }
}

resource "aws_eip" "bastion_public" {
  domain     = "vpc"
  instance   = aws_instance.bastion_public.id
  tags       = { Name = "bastion-public-eip" }
  depends_on = [aws_internet_gateway.main]
}

# ------------------------------------------------------------------------------
# bastion-ssm: no public IP, no key pair, no inbound rules, no sshd. The
# endpoints exist first, so the agent registers on its first try.
# ------------------------------------------------------------------------------

resource "aws_instance" "bastion_ssm" {
  ami                         = data.aws_ami.al2023.id
  instance_type               = "t3.micro"
  subnet_id                   = aws_subnet.private.id
  private_ip                  = local.bastion_ssm_ip
  associate_public_ip_address = false
  vpc_security_group_ids      = [aws_security_group.bastion_ssm.id]
  iam_instance_profile        = aws_iam_instance_profile.bastion_ssm.name
  user_data                   = file("${path.module}/scripts/bastion_ssm.sh")
  user_data_replace_on_change = true

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_type = "gp3"
    encrypted   = true
  }

  tags = { Name = "bastion-ssm" }

  depends_on = [
    aws_vpc_endpoint.ssm,
    aws_iam_role_policy_attachment.bastion_ssm,
    aws_vpc_security_group_egress_rule.bastion_ssm_https_out,
    aws_vpc_security_group_ingress_rule.endpoint_https_from_bastion_ssm,
  ]

  lifecycle {
    ignore_changes = [ami]
  }
}
