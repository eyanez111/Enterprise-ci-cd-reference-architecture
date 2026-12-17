resource "hcloud_ssh_key" "lab" {
  name       = "rke2-lab"
  public_key = trimspace(file(pathexpand(var.ssh_public_key)))
}

resource "hcloud_network" "lab" {
  name     = "rke2-lab"
  ip_range = "10.20.0.0/16"
}

resource "hcloud_network_subnet" "nodes" {
  network_id   = hcloud_network.lab.id
  type         = "cloud"
  network_zone = "eu-central"
  ip_range     = "10.20.1.0/24"
}

# Hetzner Cloud firewalls filter public traffic. Node traffic stays private.
resource "hcloud_firewall" "lab" {
  name = "rke2-lab"
  dynamic "rule" {
    for_each = ["22", "443"]
    content {
      direction  = "in"
      protocol   = "tcp"
      port       = rule.value
      source_ips = [var.admin_cidr]
    }
  }
}

resource "hcloud_server" "node" {
  count        = var.node_count
  name         = count.index == 0 ? "lab-server" : "lab-worker-${count.index}"
  image        = "ubuntu-24.04"
  location     = var.location
  server_type  = count.index == 0 ? var.server_type : var.worker_type
  ssh_keys     = [hcloud_ssh_key.lab.id]
  firewall_ids = [hcloud_firewall.lab.id]
  public_net {
    ipv4_enabled = true
    ipv6_enabled = false
  }
  network {
    network_id = hcloud_network.lab.id
    ip         = "10.20.1.${10 + count.index}"
  }
  depends_on = [hcloud_network_subnet.nodes]
}

output "addresses" {
  description = "Public IPv4 addresses in server, worker 1, optional worker 2 order."
  value       = hcloud_server.node[*].ipv4_address
}
