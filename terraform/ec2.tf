# ==============================================================================
# ec2.tf — AMIs, key pairs and the four instances
#
# All four require IMDSv2 and have an encrypted gp3 root volume. A newer AMI
# doesn't replace a running instance (ignore_changes); a fresh deploy picks it
# up.
# ==============================================================================

# ------------------------------------------------------------------------------
# Current AWS-provided AMIs
# ------------------------------------------------------------------------------

data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

# "Full" is the Desktop Experience install; "Core" would be the one without.
data "aws_ami" "windows_2022" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["Windows_Server-2022-English-Full-Base-*"]
  }
}

# ------------------------------------------------------------------------------
# Key pairs: public halves only. deploy.sh made the keys with ssh-keygen, and
# the private halves never leave the keys/ folder. bastion-ssm has no key.
# ------------------------------------------------------------------------------

resource "aws_key_pair" "lab" {
  for_each = toset(["bastion-public", "linux-server", "windows-server"])

  key_name   = "aws-bastion-hosts-${each.key}"
  public_key = file("${var.keys_dir}/${each.key}.pub")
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
  user_data                   = file("${path.module}/../userdata/bastion-ssm.sh")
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

# ------------------------------------------------------------------------------
# The two private servers both bastions reach
# ------------------------------------------------------------------------------

resource "aws_instance" "linux_server" {
  ami                         = data.aws_ami.al2023.id
  instance_type               = "t3.micro"
  subnet_id                   = aws_subnet.private.id
  private_ip                  = local.linux_server_ip
  associate_public_ip_address = false
  vpc_security_group_ids      = [aws_security_group.linux_server.id]
  key_name                    = aws_key_pair.lab["linux-server"].key_name
  user_data                   = file("${path.module}/../userdata/linux-server.sh")
  user_data_replace_on_change = true

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_type = "gp3"
    encrypted   = true
  }

  tags = { Name = "linux-server" }

  lifecycle {
    ignore_changes = [ami]
  }
}

resource "aws_instance" "windows_server" {
  ami                         = data.aws_ami.windows_2022.id
  instance_type               = "t3.medium"
  subnet_id                   = aws_subnet.private.id
  private_ip                  = local.windows_server_ip
  associate_public_ip_address = false
  vpc_security_group_ids      = [aws_security_group.windows_server.id]
  key_name                    = aws_key_pair.lab["windows-server"].key_name
  user_data_replace_on_change = true

  user_data = templatefile("${path.module}/../userdata/windows-server.ps1", {
    bastion_public_ip = local.bastion_public_ip
    bastion_ssm_ip    = local.bastion_ssm_ip
  })

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_type = "gp3"
    encrypted   = true
  }

  tags = { Name = "windows-server" }

  lifecycle {
    ignore_changes = [ami]
  }
}
