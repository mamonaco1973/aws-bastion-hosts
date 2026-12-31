# ==============================================================================
# variables.tf
#
# deploy.sh writes admin_cidr to terraform.tfvars (git-ignored) from this
# machine's current public IPv4 address. Everything else has a default.
# ==============================================================================

variable "admin_cidr" {
  description = "Administrator's public IPv4 address as a /32; the only source allowed to SSH to bastion-public"
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0)) && endswith(var.admin_cidr, "/32")
    error_message = "admin_cidr must be a single IPv4 address in /32 form, for example 203.0.113.10/32."
  }
}

variable "aws_region" {
  description = "Region for the lab"
  type        = string
  default     = "us-east-1"
}

variable "availability_zone" {
  description = "The lab's single Availability Zone"
  type        = string
  default     = "us-east-1a"
}

variable "keys_dir" {
  description = "Folder with the SSH keys deploy.sh generated; Terraform reads only the .pub files"
  type        = string
  default     = "../keys"
}

# ------------------------------------------------------------------------------
# Fixed private addresses, so the diagrams and the demos always match
# ------------------------------------------------------------------------------

locals {
  vpc_cidr     = "10.0.0.0/16"
  public_cidr  = "10.0.1.0/24"
  private_cidr = "10.0.2.0/24"

  bastion_public_ip = "10.0.1.10"
  bastion_ssm_ip    = "10.0.2.10"
  linux_server_ip   = "10.0.2.100"
  windows_server_ip = "10.0.2.101"

  # Pinned so AWS can never hand an endpoint one of the addresses above.
  endpoint_ips = {
    ssm         = "10.0.2.20"
    ssmmessages = "10.0.2.21"
  }
}
