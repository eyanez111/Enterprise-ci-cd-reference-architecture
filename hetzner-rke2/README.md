# A low-cost RKE2 and Rancher lab on Hetzner Cloud

Build a small Kubernetes cluster, sign in to Rancher and see which node runs the management UI. Then use the same cluster to learn GitOps with this repository’s Helm charts. **This is a disposable educational lab.** Creating the servers costs money.

[Choose a size](#1-choose-a-size) · [Create a token](#2-create-a-project-token) · [Provision](#3-provision-the-nodes) · [Install](#4-install-rke2-and-rancher) · [Sign in](#5-sign-in-to-rancher) · [Clean up](#7-delete-the-lab)

## What you build

```mermaid
flowchart TD
  PC["Local computer"] -->|HTTPS 443| LB["Public Hetzner LB11"]
  subgraph Cluster["Three CX23 nodes · private network"]
    S["Node 1 · RKE2 control plane + embedded etcd"]
    W1["Node 2 · worker 1 + Traefik"]
    W2["Node 3 · worker 2 + Traefik"]
    W1 -.->|Private API| S
    W2 -.->|Private API| S
    W1 --> R["Rancher Service"]
    W2 --> R
    R --> P["One Rancher pod on either worker"]
  end
  LB -->|Private TCP 443| W1
  LB -->|Private TCP 443| W2
```

Terraform creates the VMs, SSH key registration, firewall, private network and [LB11 load balancer](./load-balancer.tf). [bootstrap.sh](./bootstrap.sh) uses SSH to install RKE2, then Helm to install Traefik, cert-manager and Rancher. This keeps the RKE2 join token out of Terraform state and avoids paying for a dedicated Rancher VM, or managed control plane.

The first node combines the master (control plane) and embedded etcd. A scheduling taint reserves it for system work. LB11 uses round robin across the two worker listeners and passes TLS through to Traefik. TCP checks test the listener only. If a worker fails, Rancher may need time to reschedule. The only control plane and single Rancher replica remain points of failure. **Use this for education only.**

## 1. Choose a size

Hetzner’s small shared CPU instances make it one of the lower-cost options worth comparing for a self-managed Kubernetes lab. You pay for the machines and operate Kubernetes yourself. Shared CPU performance can vary, and administration takes time.

| Machine | Private IP | Role |
| --- | --- | --- |
| CX23 · lab-server | 10.20.1.10 | Kubernetes API, controllers, scheduler and etcd |
| CX23 · lab-worker-1 | 10.20.1.11 | Traefik and workloads |
| CX23 · lab-worker-2 | 10.20.1.12 | Traefik and workloads |
| LB11 | 10.20.1.5 plus a public IP | HTTPS entry point |

In [Hetzner Console](https://console.hetzner.cloud/), preview **Create Server → Falkenstein → Shared CPU → Cost-Optimized → CX23**. Check local stock and pricing, then leave without ordering. Terraform creates all three VMs. CX23 is the entry-level x86 choice for this lab. Each node has 2 vCPUs and 4 GB RAM, the [RKE2 minimum](https://docs.rke2.io/install/requirements). RKE2 recommends 8 GB. Rancher and add-ons may exhaust memory. Test one small workload at a time and increase the size if pods are evicted. Keep the architecture x86 because bootstrap installs amd64 Helm.

Estimate a short session by multiplying **hours × [3 × (hourly VM price + hourly primary IPv4 price) + hourly LB11 price]**. Check [current pricing](https://www.hetzner.com/cloud/) for monthly caps, taxes, transfer allowances and regional differences. Powering off a VM still incurs charges.

## 2. Create a project token

1. Sign in to [Hetzner Console](https://console.hetzner.cloud/) and create a dedicated project named **rke2-lab**.
2. Open that project and select **Security → API Tokens → Generate API Token**.
3. Give it a name such as **terraform-lab** and choose **Read & Write**. Terraform needs to create and delete resources.
4. Generate the token and save it in a password manager. Hetzner only shows it once. [Token instructions](https://docs.hetzner.com/cloud/api/getting-started/generating-api-token/)
5. In Bash, enter it at the hidden prompt. Keep it out of Git, shell history, screenshots and variable files.

```bash
read -rsp 'Hetzner project token: ' HCLOUD_TOKEN
echo
export HCLOUD_TOKEN
```

Use the same project token for cleanup. Repeat the prompt if you open a new shell.

## 3. Provision the nodes

Use Linux, macOS with Bash 4+ or WSL. Install Terraform 1.7+, OpenSSH, Git and jq. Run these commands from the repository root in the same shell.

```bash
cd hetzner-rke2
# Only generate a key if you need one. Never overwrite an existing key.
test -f ~/.ssh/id_ed25519.pub || ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars`. Replace the example address with your current **public IPv4 followed by /32**. Use your VPN exit address if connected. Keep `node_count = 3`. For a different key, set `ssh_public_key` to its public file and load the matching private key into your SSH agent. All nodes use Ubuntu 24.04 in the same location.

```bash
terraform init
terraform fmt -check -recursive
terraform validate
terraform test     # mock provider, no cloud resources
terraform plan -out=lab.tfplan
# Review names, sizes, location and firewall before spending money.
terraform apply lab.tfplan
terraform output addresses
```

Expect twelve resources on a fresh deployment. The output lists the server first, then workers. The firewall allows inbound TCP 22 only from your address. LB11 accepts public TCP 443. All targets use private IPs. On the nodes, direct HTTPS, the Kubernetes API and registration ports have no public ingress rule. Keep the private network dedicated to this lab. Hetzner Cloud firewalls do not filter traffic within it.

## 4. Install RKE2 and Rancher

Wait for SSH to become available. Verify each new host key against its fingerprint in the Hetzner web console using `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub` on that VM.

```bash
bash bootstrap.sh
```

The load balancer is provisioned first by Terraform. Its targets stay unhealthy until Traefik starts. The script uses the following files in order. Do not apply the directory with kubectl because steps 2–4 are Helm values.

| Order | Configuration | What happens |
| --- | --- | --- |
| 1 | [Canal](yaml/01-canal.yaml) | Insert the private interface name and stage the RKE2 HelmChartConfig before starting the server. Wait for all nodes to be Ready. |
| 2 | [Traefik](yaml/02-traefik.yaml) | Inject the admin CIDR, enable PROXY protocol and bind worker port 443 for LB11. ClusterIP keeps Kubernetes from requesting a second balancer. |
| 3 | [cert-manager](yaml/03-cert-manager.yaml) | Install certificate CRDs and controllers. |
| 4 | [Rancher](yaml/04-rancher.yaml) | Create the single replica and TLS ingress using the load balancer hostname. |

Each Helm command waits for readiness before the next release starts. The script waits for cloud-init, starts the server at `10.20.1.10`, securely pipes its join token to workers over SSH and waits for all nodes to become Ready. Canal uses the private interface. The lab assumes the same private interface name across VMs. Traefik uses worker port 443 and cert-manager issues the lab certificate. Image downloads can take several minutes.

The script pins RKE2 v1.36.7+rke2r1, Helm 3.19.0, Traefik 43.3.0, cert-manager v1.21.3 and Rancher 2.16.0. Before changing versions, check the [Rancher support matrix](https://www.suse.com/suse-rancher/support-matrix/all-supported-versions/) and [RKE2 requirements](https://docs.rke2.io/install/requirements).

## 5. Sign in to Rancher

Check **Load Balancers → lab-ingress → Targets** in Hetzner Console. Both workers should be healthy. On your local computer, run the following command and copy its output into the hosts file with administrator privileges. Use `/etc/hosts` on Linux or macOS and `C:\Windows\System32\drivers\etc\hosts` on Windows. Remove any older entry for this hostname.

```bash
echo "$(terraform output -raw ingress_ip) rancher.10.20.1.5.sslip.io"
```

Your browser connects directly to the public LB11 address on 443. Inside Kubernetes the same name resolves through sslip.io to the private LB11 address. SSH is only for provisioning and administration.

**Access control** — LB11 sends the client address using PROXY protocol. Traefik trusts only the private LB11 address and limits all HTTPS routes to your configured IPv4, the three nodes and the pod network. The node firewall alone cannot protect the public listener. Verify that another public network receives HTTP 403 before using the lab. If your IP changes, update `admin_cidr`, apply Terraform and rerun bootstrap to refresh Traefik.

Retrieve the fingerprint and initial password over SSH.

```bash
SERVER=$(terraform output -json addresses | jq -r '.[0]')
ssh root@"$SERVER"
# Run the following commands on lab-server
export PATH=/var/lib/rancher/rke2/bin:$PATH
export KUBECONFIG=/etc/rancher/rke2/rke2.yaml
kubectl get nodes -o wide
kubectl -n cattle-system get pods -l app=rancher -o wide
kubectl -n cattle-system get secret tls-rancher-ingress -o jsonpath='{.data.tls\.crt}' | base64 -d | openssl x509 -noout -fingerprint -sha256
kubectl -n cattle-system get secret bootstrap-secret -o jsonpath='{.data.bootstrapPassword}' | base64 -d
echo
```

Expect three Ready nodes with private internal IPs and one running Rancher server pod. Open [Rancher](https://rancher.10.20.1.5.sslip.io/). The lab CA is private. Compare the browser certificate’s SHA-256 fingerprint to the SSH output before accepting a site-specific exception. Enter the bootstrap password, set a unique admin password and set the canonical server URL to `https://rancher.10.20.1.5.sslip.io` so cluster agents can reach it. Open **local → Cluster Explorer → Workloads → Pods** and find Rancher in `cattle-system`. Compare its node to the command output.

## 6. Try GitOps

Use the [GitOps bootstrap guide](../helm-charts/gitops-bootstrap/) for the separate Argo CD and Argo Rollouts Helm releases. Argo CD includes controllers, services, CRDs and permissions. A single Pod manifest would leave those dependencies out. Keep its installation separate from Terraform. The existing chart creates AppProjects and ApplicationSets from [environment files](../gitops/environments/).

Run Helm and kubectl on the server with the environment above and a checkout of this repository for local chart paths. Start with production disabled. Traefik is already installed, so skip the second ingress installation. Check `kubectl top nodes` before installing optional components. Exit SSH to return to your Terraform directory.

## 7. Delete the lab

From your local `hetzner-rke2` directory, save anything you need first. Destroying the VMs deletes the cluster and its local data.

```bash
terraform plan -destroy
terraform destroy
terraform state list
unset HCLOUD_TOKEN
```

Confirm the state list is empty. Check the Hetzner project for remaining servers, load balancers and primary IPs, remove the hosts entry and revoke the project token under **Security → API Tokens**. Protect local state and saved plans until cleanup completes.

## Troubleshooting

| Symptom | First check |
| --- | --- |
| SSH times out | Check the current public IPv4, update `admin_cidr` and reapply. Retry after first boot. |
| Worker never joins | On the worker, inspect `journalctl -u rke2-agent -n 80` and `ip -br addr`. Check the private interface matches the server’s Canal configuration. |
| Rancher stays Pending | On the server, run `kubectl get events -A --sort-by=.lastTimestamp` and check worker memory. |
| Browser cannot connect | Check the public LB11 hosts entry, admin CIDR and both target health checks and run `kubectl -n traefik get pods -o wide` on the server. |
| Rancher agents cannot connect | Check whether cluster DNS filters private sslip.io answers. The hostname must resolve to 10.20.1.5 inside the cluster. |
| Interrupted installation | Fix the reported problem and rerun `bash bootstrap.sh`. Active RKE2 services are skipped and Helm reconciles the releases. |

Start with a fresh lab. Moving from the earlier private setup changes the listener and requires matching Traefik settings. Terraform does not drain nodes or remove Kubernetes node records. For a different topology, destroy and recreate this disposable lab.
