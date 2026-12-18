mock_provider "hcloud" {}

variables {
  admin_cidr     = "192.0.2.42/32"
  ssh_public_key = "tests/topology.tftest.hcl"
}

run "default_pair" {
  command = plan
  assert {
    condition     = length(hcloud_load_balancer_target.worker) == 1 && !hcloud_load_balancer_network.ingress.enable_public_interface && hcloud_load_balancer_service.https.listen_port == 443
    error_message = "Expected a private HTTPS load balancer with one target."
  }
  assert {
    condition     = length(hcloud_server.node) == 2 && hcloud_server.node[1].name == "lab-worker-1"
    error_message = "Expected a server and a worker."
  }
}

run "extra_worker" {
  command = plan
  variables { node_count = 3 }
  assert {
    condition     = length(hcloud_load_balancer_target.worker) == 2 && alltrue([for t in hcloud_load_balancer_target.worker : t.use_private_ip])
    error_message = "Expected two private worker targets."
  }
  assert {
    condition     = length(hcloud_server.node) == 3 && hcloud_server.node[2].name == "lab-worker-2"
    error_message = "Expected a second worker."
  }
}

run "reject_public_access" {
  command = plan
  variables { admin_cidr = "0.0.0.0/0" }
  expect_failures = [var.admin_cidr]
}
