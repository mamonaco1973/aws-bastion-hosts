# ==============================================================================
# endpoints.tf — Systems Manager, reached without leaving the VPC
#
#   ssm          registration, heartbeats, inventory
#   ssmmessages  the agent's outbound channel: sessions and Run Command
#
# The older ec2messages endpoint isn't needed: SSM Agent 3.3.40 and newer uses
# ssmmessages for everything ec2messages used to carry.
#
# Private DNS makes ssm.us-east-1.amazonaws.com resolve to these addresses
# inside the VPC, so the agent needs no configuration.
# ==============================================================================

resource "aws_vpc_endpoint" "ssm" {
  for_each = local.endpoint_ips

  vpc_id              = aws_vpc.main.id
  service_name        = "com.amazonaws.${var.aws_region}.${each.key}"
  vpc_endpoint_type   = "Interface"
  private_dns_enabled = true
  subnet_ids          = [aws_subnet.private.id]
  security_group_ids  = [aws_security_group.ssm_endpoint.id]

  subnet_configuration {
    subnet_id = aws_subnet.private.id
    ipv4      = each.value
  }

  tags = { Name = "${each.key}-endpoint" }
}
