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
  default = 2
  validation {
    condition     = contains([2, 3], var.node_count)
    error_message = "Choose 2 or 3 total nodes."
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
  default = "cx33"
}

variable "worker_type" {
  type    = string
  default = "cx33"
}
