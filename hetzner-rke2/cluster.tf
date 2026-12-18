# Run only after the infrastructure exists. Never read state from inside apply.
resource "terraform_data" "cluster" {
  triggers_replace = {
    ids       = hcloud_server.node[*].id
    addresses = hcloud_server.node[*].ipv4_address
    sizes     = hcloud_server.node[*].server_type
    admin     = var.admin_cidr
    script    = filesha256("${path.module}/bootstrap.sh")
    values    = { for f in fileset(path.module, "yaml/*.yaml") : f => filesha256("${path.module}/${f}") }
  }

  depends_on = [hcloud_load_balancer_target.worker, hcloud_load_balancer_service.https]

  provisioner "local-exec" {
    working_dir = path.module
    command     = "bash ./bootstrap.sh"
    environment = {
      LAB_NODES    = join(" ", hcloud_server.node[*].ipv4_address)
      LAB_ADMIN    = var.admin_cidr
      HCLOUD_TOKEN = ""
    }
  }
}

output "hosts_entry" {
  value = "${hcloud_load_balancer.ingress.ipv4} rancher.10.20.1.5.sslip.io argocd.10.20.1.5.sslip.io"
}
