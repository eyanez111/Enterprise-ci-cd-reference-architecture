variable "admin_cidr" {
  description = "Your current public IPv4 address with /32."
  type        = string
  validation {
    condition     = can(cidrnetmask(var.admin_cidr)) && endswith(var.admin_cidr, "/32") && var.admin_cidr != "203.0.113.10/32"
    error_message = "Replace the example with your own IPv4 /32."
  }
}

variable "ssh_public_key" {
  type    = string
  default = "~/.ssh/id_ed25519.pub"
}

variable "node_count" {
  type    = number
  default = 3
  validation {
    condition     = var.node_count >= 3 && var.node_count <= 10 && floor(var.node_count) == var.node_count
    error_message = "Choose a whole number from 3 to 10 including the server."
  }
}

variable "location" {
  type    = string
  default = "fsn1"
  validation {
    condition     = contains(["fsn1", "nbg1", "hel1"], var.location)
    error_message = "Choose an EU location in eu-central."
  }
}

variable "server_type" {
  type    = string
  default = "cx23"
}

variable "worker_type" {
  type    = string
  default = "cx23"
}
