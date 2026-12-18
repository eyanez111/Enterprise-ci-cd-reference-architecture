# Linux lab · RKE2, Rancher and Argo CD on Hetzner

One Terraform apply builds a small Kubernetes environment for learning cluster management and GitOps. You get one control plane with embedded etcd, two workers and a public LB11. Open both dashboards from your Linux laptop over HTTPS. **This lab incurs charges until you destroy it.**

[Install Terraform](#2-prepare-your-linux-laptop) · [Deploy](#5-create-the-cluster) · [Sign in](#6-open-both-dashboards) · [Scale](#7-change-node-sizes-or-add-workers) · [Clean up](#8-delete-the-lab)

## Default architecture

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
    W1 --> A["Argo CD Service"]
    W2 --> A
    A --> D["Argo CD server and GitOps controllers"]
  end
  LB -->|Private TCP 443| W1
  LB -->|Private TCP 443| W2
```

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

## 2. Prepare your Linux laptop

Use Bash. On Ubuntu or Debian, install the tools below. If `terraform version` already reports Terraform 1.7 or newer in the 1.x series, skip the second block.

```bash
sudo apt-get update
sudo apt-get install -y ca-certificates curl gnupg git openssh-client jq nano
```

Install Terraform from the [HashiCorp package repository](https://developer.hashicorp.com/terraform/install). For other Linux distributions, follow the distribution-specific instructions on that page.

```bash
curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor --yes -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
sudo chmod 644 /usr/share/keyrings/hashicorp-archive-keyring.gpg
. /etc/os-release
echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $VERSION_CODENAME main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
sudo apt-get update
sudo apt-get install -y terraform
terraform version
```

## 3. Create a project token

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

## 4. Configure the lab

Clone once, then work from the lab directory. Use a fresh checkout for a new lab. Keep the original directory and Terraform state for an existing deployment.

```bash
git clone https://github.com/eyanez111/Enterprise-ci-cd-reference-architecture.git
cd Enterprise-ci-cd-reference-architecture/hetzner-rke2
test -f ~/.ssh/id_ed25519 || ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519
eval "$(ssh-agent -s)"
ssh-add ~/.ssh/id_ed25519
cp -n terraform.tfvars.example terraform.tfvars
curl -4fsS https://api.ipify.org && echo
nano terraform.tfvars
```

Replace the sample address with the IPv4 printed above followed by `/32`. Use the same network or VPN for installation and browser access. For a custom key, change both the ssh-add path and the public key path. Only the public key is uploaded. The bootstrap accepts new SSH host keys on first use and rejects changed keys. Use a dedicated project and trusted network.

```hcl
admin_cidr     = "203.0.113.10/32" # Replace this example
ssh_public_key = "~/.ssh/id_ed25519.pub"
location       = "fsn1"
node_count     = 3
server_type    = "cx23"
worker_type    = "cx23"
```

## 5. Create the cluster

```bash
terraform init
terraform fmt -check -recursive
terraform validate
terraform test
terraform plan -out=lab.tfplan
# Review the sizes, location, address and cost before applying.
terraform apply lab.tfplan
```

The tests use a mock provider. Applying the saved plan creates billable resources immediately. Keep the terminal open while the nodes start and images download.

[main.tf](main.tf) creates the servers, network, firewall and SSH key registration. [load-balancer.tf](load-balancer.tf) sends TCP 443 to private worker addresses. [cluster.tf](cluster.tf) runs [bootstrap.sh](bootstrap.sh) from your laptop via SSH. The join token moves between machines through SSH and stays out of Terraform state.

| Order | File | Purpose |
| --- | --- | --- |
| 1 | [Canal](yaml/01-canal.yaml) | Configure private networking, start RKE2 and wait for Ready nodes |
| 2 | [Traefik](yaml/02-traefik.yaml) | Listen on worker port 443 and restrict dashboard access |
| 3 | [cert-manager](yaml/03-cert-manager.yaml) | Install certificate controllers and CRDs |
| 4 | [Rancher](yaml/04-rancher.yaml) | Run one management replica in cattle-system |
| 5 | [Argo CD](yaml/05-argocd.yaml) | Install the GitOps controllers, UI and lab TLS issuer in argocd |

Terraform tracks the bootstrap inputs. Helm installs each release in sequence on the server. Individual releases are managed by Helm. Terraform cannot detect manual changes inside Kubernetes. To rerun a successful bootstrap, use `terraform apply -replace=terraform_data.cluster`. If setup fails, the servers still cost money. Fix the error and run `terraform apply` again or destroy the lab.

## 6. Open both dashboards

Check **Hetzner Console → Load Balancers → lab-ingress → Targets** for two healthy workers. Run the following on your laptop. Add the printed line to `/etc/hosts`, replacing older entries for these names.

```bash
terraform output -raw hosts_entry && echo
sudo nano /etc/hosts
SERVER=$(terraform output -json addresses | jq -r '.[0]')
ssh root@"$SERVER"
```

Your browser uses the public LB11 address. Inside the cluster, sslip.io resolves the same hostnames to the private LB11 address. Traefik trusts PROXY protocol from 10.20.1.5 only and permits your IPv4, node private IPs and the pod network. The node firewall permits SSH from your IPv4. Check that a different public IP receives HTTP 403 using the same hosts entry.

On **lab-server**, check readiness and read the certificate fingerprints and temporary login passwords. Keep this output private.

```bash
export PATH=/var/lib/rancher/rke2/bin:$PATH
export KUBECONFIG=/etc/rancher/rke2/rke2.yaml
kubectl get nodes -o wide
helm list -A
kubectl get ingress,certificate -A
for pair in cattle-system/tls-rancher-ingress argocd/argocd-server-tls; do
  echo "$pair"
  kubectl -n "${pair%/*}" get secret "${pair#*/}" -o jsonpath='{.data.tls\.crt}' | base64 -d | openssl x509 -noout -fingerprint -sha256
done
echo "Rancher"
kubectl -n cattle-system get secret bootstrap-secret -o jsonpath='{.data.bootstrapPassword}' | base64 -d
echo
echo "Argo CD"
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
echo
```

Both dashboards use lab certificates. Verify the browser fingerprint against the corresponding SSH output before accepting any site-specific exception.

1. Open [Rancher](https://rancher.10.20.1.5.sslip.io), enter the bootstrap password, set a unique password and confirm the HTTPS server URL. Open the local cluster and check all nodes are Ready.
2. Open [Argo CD](https://argocd.10.20.1.5.sslip.io), log in as `admin` and change the password under **User Info**. After verifying the new login, delete the temporary secret with `kubectl -n argocd delete secret argocd-initial-admin-secret`.
3. An empty Applications screen is expected. To deploy workloads later, follow the [GitOps bootstrap guide](../helm-charts/gitops-bootstrap/). Skip its Argo CD and Traefik installs. Argo Rollouts is a separate optional controller.
4. Run `exit` to return to your laptop.

## 7. Change node sizes or add workers

Edit only `terraform.tfvars`. The count includes one server. This lab accepts 3–10 total nodes. Each additional node joins as a worker and becomes a private LB11 target. Adding workers does not replicate etcd.

| Goal | Change |
| --- | --- |
| Add one worker to the default cluster | Set `node_count = 4` and leave both types unchanged |
| Give the server more memory | Set `server_type = "cx33"` |
| Increase every worker size | Set `worker_type = "cx33"` |

For example, to start a fresh lab with one larger server and three small workers, change these three lines.

```hcl
node_count  = 4
server_type = "cx33"
worker_type = "cx23"
```

```bash
terraform plan -out=resize.tfplan
# For a worker addition, expect a new VM, a new target and bootstrap replacement.
terraform apply resize.tfplan
```

Check the Ready count and LB11 targets again. Resizing may stop or replace machines. Back up data first. If a plan replaces the only server, stop and plan a fresh deployment. For this disposable lab, rebuild when shrinking or replacing nodes because Terraform does not drain workloads or remove stale Kubernetes node records. Use available x86 types and check project quotas before scaling.

## 8. Delete the lab

From the same laptop directory with the project token exported, save any data you need, then run the following.

```bash
terraform plan -destroy
terraform destroy
terraform state list
unset HCLOUD_TOKEN
```

Confirm the state list is empty. Check Hetzner for remaining servers, primary IPs and load balancers. Remove the hosts entry and revoke the token. Keep state and saved plans private.

## Troubleshooting

| Symptom | First check |
| --- | --- |
| SSH fails | Check `ssh-add -l` and your current IPv4. Verify changed SSH fingerprints in the Hetzner console before updating known hosts. |
| Dashboard returns 403 | Update `admin_cidr` to your current public IPv4 /32 and run `terraform apply` to refresh both the firewall and Traefik. |
| Pods stay Pending or restart | On the server with the environment from step 6, run `kubectl top nodes` and `kubectl get events -A --sort-by=.lastTimestamp`. Increase memory if needed. |
| Agent cannot reach Rancher | Verify cluster DNS allows private sslip.io answers and both LB11 targets are healthy. |
