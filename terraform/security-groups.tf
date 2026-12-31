# ==============================================================================
# security-groups.tf — one group per instance, one for the VPC endpoints
#
# Every rule is its own resource, so groups can reference each other without a
# dependency cycle. Terraform removes AWS's default allow-all egress rule, so
# what is written here is all there is. Security groups are stateful: the two
# servers need no egress rules to answer a connection.
# ==============================================================================

resource "aws_security_group" "bastion_public" {
  name        = "bastion-public-sg"
  description = "Public bastion: SSH from the administrator only"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "bastion-public-sg" }
}

resource "aws_security_group" "bastion_ssm" {
  name        = "bastion-ssm-sg"
  description = "SSM bastion: no inbound rules at all"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "bastion-ssm-sg" }
}

resource "aws_security_group" "linux_server" {
  name        = "linux-server-sg"
  description = "Private Linux server: SSH from the bastions"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "linux-server-sg" }
}

resource "aws_security_group" "windows_server" {
  name        = "windows-server-sg"
  description = "Private Windows server: RDP from the bastions"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "windows-server-sg" }
}

resource "aws_security_group" "ssm_endpoint" {
  name        = "ssm-endpoint-sg"
  description = "SSM interface endpoints: HTTPS from the SSM bastion"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "ssm-endpoint-sg" }
}

# ------------------------------------------------------------------------------
# bastion-public-sg
# ------------------------------------------------------------------------------

resource "aws_vpc_security_group_ingress_rule" "bastion_public_ssh_in" {
  security_group_id = aws_security_group.bastion_public.id
  description       = "SSH from the administrator"
  cidr_ipv4         = var.admin_cidr
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
}

resource "aws_vpc_security_group_egress_rule" "bastion_public_ssh_out" {
  security_group_id            = aws_security_group.bastion_public.id
  description                  = "SSH to linux-server"
  referenced_security_group_id = aws_security_group.linux_server.id
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
}

resource "aws_vpc_security_group_egress_rule" "bastion_public_rdp_out" {
  security_group_id            = aws_security_group.bastion_public.id
  description                  = "RDP to windows-server"
  referenced_security_group_id = aws_security_group.windows_server.id
  ip_protocol                  = "tcp"
  from_port                    = 3389
  to_port                      = 3389
}

# ------------------------------------------------------------------------------
# bastion-ssm-sg: outbound only. There is deliberately no ingress rule.
# ------------------------------------------------------------------------------

resource "aws_vpc_security_group_egress_rule" "bastion_ssm_https_out" {
  security_group_id            = aws_security_group.bastion_ssm.id
  description                  = "HTTPS to the SSM endpoints"
  referenced_security_group_id = aws_security_group.ssm_endpoint.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
}

resource "aws_vpc_security_group_egress_rule" "bastion_ssm_ssh_out" {
  security_group_id            = aws_security_group.bastion_ssm.id
  description                  = "SSH to linux-server"
  referenced_security_group_id = aws_security_group.linux_server.id
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
}

resource "aws_vpc_security_group_egress_rule" "bastion_ssm_rdp_out" {
  security_group_id            = aws_security_group.bastion_ssm.id
  description                  = "RDP to windows-server"
  referenced_security_group_id = aws_security_group.windows_server.id
  ip_protocol                  = "tcp"
  from_port                    = 3389
  to_port                      = 3389
}

# ------------------------------------------------------------------------------
# linux-server-sg
# ------------------------------------------------------------------------------

resource "aws_vpc_security_group_ingress_rule" "linux_ssh_from_bastion_public" {
  security_group_id            = aws_security_group.linux_server.id
  description                  = "SSH from bastion-public"
  referenced_security_group_id = aws_security_group.bastion_public.id
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
}

resource "aws_vpc_security_group_ingress_rule" "linux_ssh_from_bastion_ssm" {
  security_group_id            = aws_security_group.linux_server.id
  description                  = "SSH from bastion-ssm"
  referenced_security_group_id = aws_security_group.bastion_ssm.id
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
}

# ------------------------------------------------------------------------------
# windows-server-sg
# ------------------------------------------------------------------------------

resource "aws_vpc_security_group_ingress_rule" "windows_rdp_from_bastion_public" {
  security_group_id            = aws_security_group.windows_server.id
  description                  = "RDP from bastion-public"
  referenced_security_group_id = aws_security_group.bastion_public.id
  ip_protocol                  = "tcp"
  from_port                    = 3389
  to_port                      = 3389
}

resource "aws_vpc_security_group_ingress_rule" "windows_rdp_from_bastion_ssm" {
  security_group_id            = aws_security_group.windows_server.id
  description                  = "RDP from bastion-ssm"
  referenced_security_group_id = aws_security_group.bastion_ssm.id
  ip_protocol                  = "tcp"
  from_port                    = 3389
  to_port                      = 3389
}

# ------------------------------------------------------------------------------
# ssm-endpoint-sg
# ------------------------------------------------------------------------------

resource "aws_vpc_security_group_ingress_rule" "endpoint_https_from_bastion_ssm" {
  security_group_id            = aws_security_group.ssm_endpoint.id
  description                  = "HTTPS from bastion-ssm"
  referenced_security_group_id = aws_security_group.bastion_ssm.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
}
