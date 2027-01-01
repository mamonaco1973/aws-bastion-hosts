# ==============================================================================
# main.tf — provider, the administrator's address, and the fixed private IPs
# ==============================================================================

terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = local.region

  default_tags {
    tags = {
      Lab = "aws-bastion-hosts"
    }
  }
}

# apply.sh sets this through TF_VAR_admin_cidr.
variable "admin_cidr" {
  description = "Administrator's public IPv4 address as a /32; the only source allowed to SSH to bastion-public"
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0)) && endswith(var.admin_cidr, "/32")
    error_message = "admin_cidr must be a single IPv4 address in /32 form, for example 203.0.113.10/32."
  }
}

# ------------------------------------------------------------------------------
# Fixed private addresses, so the diagrams and the demos always match
# ------------------------------------------------------------------------------

locals {
  region            = "us-east-1"
  availability_zone = "us-east-1a"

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
