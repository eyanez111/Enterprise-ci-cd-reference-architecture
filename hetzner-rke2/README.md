# A low-cost RKE2 and Rancher lab on Hetzner Cloud

Build a small Kubernetes cluster, sign in to Rancher and see which node runs the management UI. Then use the same cluster to learn GitOps with this repository’s Helm charts. **This is a disposable educational lab.** Creating the servers costs money.

[Choose a size](#1-choose-a-size) · [Create a token](#2-create-a-project-token) · [Provision](#3-provision-the-nodes) · [Install](#4-install-rke2-and-rancher) · [Sign in](#5-sign-in-to-rancher) · [Clean up](#7-delete-the-lab)

## What you build

```mermaid
flowchart TD
  PC[Your computer] -->|SSH from your IP| S[lab-server · RKE2 API and etcd]
  PC -->|HTTPS from your IP| T[Traefik on worker 1]
  T --> R[Rancher Service]
  R --> P[One Rancher server pod on a worker]
  W1[lab-worker-1] -->|Private network| S
  W2[Optional lab-worker-2] -.->|Private network| S
```

Terraform creates the VMs, SSH key registration, firewall and private network. [bootstrap.sh](./bootstrap.sh) uses SSH to install RKE2, then Helm to install Traefik, cert-manager and Rancher. This keeps the RKE2 join token out of Terraform state and avoids paying for a dedicated Rancher VM, managed control plane or external load balancer.

The server has a scheduling taint so ordinary workloads land on workers. With two nodes, worker 1 hosts Rancher. With three, either worker can host the single Rancher replica. Traefik on worker 1 can route to both. Losing worker 1 still breaks this guide’s browser entry point. Losing the only server takes down the Kubernetes API and etcd. **Neither layout is highly available.** Keep important data and production credentials elsewhere.

## 1. Choose a size

Hetzner’s small shared CPU instances make it one of the lower-cost options worth comparing for a self-managed Kubernetes lab. You pay for the machines and operate Kubernetes yourself. Shared CPU performance can vary, and administration takes time.

| Lab | Total VMs | Suggested starting size | What to try |
| --- | ---: | --- | --- |
| Starter | 2 | One CX33 server and one CX33 worker | Rancher, scheduling and a small app |
| GitOps | 3 | Add one CX33 worker | Argo CD, rollouts and more workloads |

In [Hetzner Console](https://console.hetzner.cloud/), preview **Create Server** in Falkenstein, Germany. Look under shared CPU for a small x86 plan with **4 vCPU and 8 GB RAM** per node. Check availability and the current price before applying. Leave the creation screen without ordering anything. Terraform creates the machines. If CX33 is unavailable, set the equivalent x86 plan IDs in your variables. The script downloads an amd64 Helm binary.

Estimate a short session by multiplying **hours × node count × (hourly VM price + hourly primary IPv4 price)**. Check [current pricing](https://www.hetzner.com/cloud/) for monthly caps, taxes, transfer allowances and regional differences. A third identical node adds roughly 50% to the hourly infrastructure cost. Start with two and check memory before adding monitoring or CI runners. Powering off a VM still incurs charges.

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

Edit `terraform.tfvars`. Replace the example address with your current **public IPv4 followed by /32**. Use your VPN exit address if connected. Choose `node_count = 2` or `3`. For a different key, set `ssh_public_key` to its public file and load the matching private key into your SSH agent. All nodes use Ubuntu 24.04 in the same location.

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

Expect six resources for two nodes or seven for three. The output lists the server first, then workers. The firewall allows inbound TCP 22 and 443 only from your address. The Kubernetes API and registration ports have no public ingress rule. Keep the private network dedicated to this lab. Hetzner Cloud firewalls do not filter traffic within it.

## 4. Install RKE2 and Rancher

Wait for SSH to become available. Verify each new host key against its fingerprint in the Hetzner web console using `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub` on that VM.

```bash
bash bootstrap.sh
```

The script waits for cloud-init, starts the server at `10.20.1.10`, securely pipes its join token to workers over SSH and waits for all nodes to become Ready. Canal uses the private interface. The lab assumes the same private interface name across VMs. Traefik uses worker port 443 and cert-manager issues the lab certificate. Image downloads can take several minutes.

The script pins RKE2 v1.36.7+rke2r1, Helm 3.19.0, Traefik 43.3.0, cert-manager v1.21.3 and Rancher 2.16.0. Before changing versions, check the [Rancher support matrix](https://www.suse.com/suse-rancher/support-matrix/all-supported-versions/) and [RKE2 requirements](https://docs.rke2.io/install/requirements).

## 5. Sign in to Rancher

Copy the last hosts entry printed by the script into your **browser computer’s** hosts file with administrator privileges. Use `/etc/hosts` on Linux or macOS and `C:\Windows\System32\drivers\etc\hosts` on Windows. Replace the placeholder with worker 1’s public IPv4.

```text
<worker-1-public-ip> rancher.10.20.1.11.sslip.io
```

Inside Kubernetes, sslip.io resolves that name to worker 1’s private IP. Your local override sends browser traffic to its public IP. No domain purchase is needed.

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

Expect two or three Ready nodes with private internal IPs and one running Rancher server pod. Open [Rancher](https://rancher.10.20.1.11.sslip.io). The lab CA is private. Compare the browser certificate’s SHA-256 fingerprint to the SSH output before accepting a site-specific exception. Enter the bootstrap password, set a unique admin password and confirm the displayed server URL. Open **local → Cluster Explorer → Workloads → Pods** and find Rancher in `cattle-system`. Compare its node to the command output.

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

Confirm the state list is empty. Check the Hetzner project for remaining servers and primary IPs, remove the hosts entry and revoke the project token under **Security → API Tokens**. Protect local state and saved plans until cleanup completes.

## Troubleshooting

| Symptom | First check |
| --- | --- |
| SSH times out | Check the current public IPv4, update `admin_cidr` and reapply. Retry after first boot. |
| Worker never joins | On the worker, inspect `journalctl -u rke2-agent -n 80` and `ip -br addr`. Check the private interface matches the server’s Canal configuration. |
| Rancher stays Pending | On the server, run `kubectl get events -A --sort-by=.lastTimestamp` and check worker memory. |
| Browser cannot connect | Confirm the local hosts entry points to worker 1 and run `kubectl -n traefik get pods -o wide` on the server. |
| Rancher agents cannot connect | Check whether cluster DNS filters private sslip.io answers. The hostname must resolve to 10.20.1.11 inside the cluster. |
| Interrupted installation | Fix the reported problem and rerun `bash bootstrap.sh`. Active RKE2 services are skipped and Helm reconciles the releases. |

Choose the node count before installation. Terraform does not drain nodes or remove Kubernetes node records. For a different topology, destroy and recreate this disposable lab.
