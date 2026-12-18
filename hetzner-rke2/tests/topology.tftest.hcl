mock_provider "hcloud" {}

variables {
  admin_cidr     = "192.0.2.42/32"
  ssh_public_key = "tests/topology.tftest.hcl"
}

run "public_ingress" {
  command = plan
  assert {
    condition     = length(hcloud_load_balancer_target.worker) == 2 && hcloud_load_balancer_network.ingress.enable_public_interface && hcloud_load_balancer_service.https.proxyprotocol && hcloud_load_balancer_service.https.listen_port == 443
    error_message = "Expected a public HTTPS load balancer with two targets and PROXY protocol."
  }
  assert {
    condition     = length(hcloud_server.node) == 3 && alltrue([for n in hcloud_server.node : n.server_type == "cx23"])
    error_message = "Expected three CX23 nodes."
  }
}

run "private_workers" {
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

run "reject_two_nodes" {
  command = plan
  variables { node_count = 2 }
  expect_failures = [var.node_count]
}

run "larger_lab" {
  command = plan
  variables {
    node_count  = 5
    server_type = "cx33"
    worker_type = "cx43"
  }
  assert {
    condition     = length(hcloud_server.node) == 5 && length(hcloud_load_balancer_target.worker) == 4 && hcloud_server.node[0].server_type == "cx33" && hcloud_server.node[4].server_type == "cx43"
    error_message = "Expected one larger control plane and four worker targets."
  }
}
