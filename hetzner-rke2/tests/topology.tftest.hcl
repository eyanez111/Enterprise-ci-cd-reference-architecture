mock_provider "hcloud" {}

variables {
  admin_cidr     = "192.0.2.42/32"
  ssh_public_key = "tests/topology.tftest.hcl"
}

run "default_pair" {
  command = plan
  assert {
    condition     = length(hcloud_server.node) == 2 && hcloud_server.node[1].name == "lab-worker-1"
    error_message = "Expected a server and a worker."
  }
}

run "extra_worker" {
  command = plan
  variables { node_count = 3 }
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
