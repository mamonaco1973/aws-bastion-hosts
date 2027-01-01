# ==============================================================================
# servers.tf — the private Linux and Windows servers both bastions reach
#
# IMDSv2 only, encrypted gp3 disks. A newer AMI doesn't replace a running
# instance (ignore_changes); a fresh build picks it up.
# ==============================================================================

# "Full" is the Desktop Experience install; "Core" would be the one without.
data "aws_ami" "windows_2022" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["Windows_Server-2022-English-Full-Base-*"]
  }
}

resource "aws_instance" "linux_server" {
  ami                         = data.aws_ami.al2023.id
  instance_type               = "t3.micro"
  subnet_id                   = aws_subnet.private.id
  private_ip                  = local.linux_server_ip
  associate_public_ip_address = false
  vpc_security_group_ids      = [aws_security_group.linux_server.id]
  key_name                    = aws_key_pair.lab["linux-server"].key_name
  user_data                   = file("${path.module}/scripts/linux_server.sh")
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

  user_data = templatefile("${path.module}/scripts/windows_server.ps1", {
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
