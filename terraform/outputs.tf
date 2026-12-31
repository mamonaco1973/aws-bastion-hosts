# ==============================================================================
# outputs.tf — everything the scripts need, so none of them is ever edited
# ==============================================================================

output "aws_region" { value = var.aws_region }
output "vpc_id" { value = aws_vpc.main.id }
output "private_subnet_id" { value = aws_subnet.private.id }

output "bastion_public_id" { value = aws_instance.bastion_public.id }
output "bastion_public_eip" { value = aws_eip.bastion_public.public_ip }
output "bastion_public_ip" { value = aws_instance.bastion_public.private_ip }

output "bastion_ssm_id" { value = aws_instance.bastion_ssm.id }
output "bastion_ssm_ip" { value = aws_instance.bastion_ssm.private_ip }
output "bastion_ssm_sg_id" { value = aws_security_group.bastion_ssm.id }

output "linux_server_id" { value = aws_instance.linux_server.id }
output "linux_server_ip" { value = aws_instance.linux_server.private_ip }

output "windows_server_id" { value = aws_instance.windows_server.id }
output "windows_server_ip" { value = aws_instance.windows_server.private_ip }

output "endpoint_ids" { value = [for e in aws_vpc_endpoint.ssm : e.id] }
