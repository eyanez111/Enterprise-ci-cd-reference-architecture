resource "hcloud_load_balancer" "ingress" {
  name               = "lab-ingress"
  load_balancer_type = "lb11"
  location           = var.location
  algorithm {
    type = "round_robin"
  }
}

resource "hcloud_load_balancer_network" "ingress" {
  load_balancer_id        = hcloud_load_balancer.ingress.id
  subnet_id               = hcloud_network_subnet.nodes.id
  ip                      = "10.20.1.5"
  enable_public_interface = true
}

resource "hcloud_load_balancer_target" "worker" {
  count            = var.node_count - 1
  type             = "server"
  load_balancer_id = hcloud_load_balancer.ingress.id
  server_id        = hcloud_server.node[count.index + 1].id
  use_private_ip   = true
  depends_on       = [hcloud_load_balancer_network.ingress]
}

resource "hcloud_load_balancer_service" "https" {
  load_balancer_id = hcloud_load_balancer.ingress.id
  protocol         = "tcp"
  listen_port      = 443
  destination_port = 443
  proxyprotocol    = true
  health_check {
    protocol = "tcp"
    port     = 443
    interval = 15
    timeout  = 5
    retries  = 3
  }
  depends_on = [hcloud_load_balancer_network.ingress]
}

output "ingress_ip" {
  value = hcloud_load_balancer.ingress.ipv4
}

output "admin_cidr" {
  value = var.admin_cidr
}
