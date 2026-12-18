#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
read -ra ips <<< "${LAB_NODES:?Run terraform apply}"
admin=${LAB_ADMIN:?Missing admin CIDR}
remote() {
  ssh -o StrictHostKeyChecking=accept-new -o BatchMode=yes -o ConnectTimeout=10 "root@${ips[$1]}" "${@:2}"
}

for i in "${!ips[@]}"; do
  for ((attempt=0; attempt<60; attempt++)); do
    if remote "$i" true 2>/dev/null; then break; fi
    sleep 5
  done
  remote "$i" 'cloud-init status --wait && install -d -m 700 /etc/rancher/rke2'
done

tar -cf - yaml/*.yaml | remote 0 "tar -xf - -C /root"

for i in "${!ips[@]}"; do
  role=server
  if (( i > 0 )); then
    role=agent
    remote 0 'cat /var/lib/rancher/rke2/server/node-token' |
      remote "$i" 'umask 077; cat > /etc/rancher/rke2/join-token'
  fi
  remote "$i" bash -s -- "$role" "10.20.1.$((10+i))" <<'NODE'
set -euo pipefail
role=$1
ip=$2
iface=$(ip -o -4 addr show | awk -v addr="$ip" 'index($4,addr "/")==1 {print $2}')
[[ -n "$iface" ]] || { echo "Private IP $ip missing" >&2; exit 1; }
if [[ $role == server ]]; then
  manifests=/var/lib/rancher/rke2/server/manifests
  mkdir -p "$manifests"
  sed "s/PRIVATE_INTERFACE/$iface/" /root/yaml/01-canal.yaml > "$manifests/rke2-canal-config.yaml"
fi
umask 077
config=/etc/rancher/rke2/config.yaml
{
  echo "node-ip: $ip"
  if [[ $role == server ]]; then
    echo "advertise-address: $ip"
    echo 'ingress-controller: none'
    echo 'node-taint: ["node-role.kubernetes.io/control-plane:NoSchedule"]'
  else
    echo 'server: https://10.20.1.10:9345'
    echo 'token-file: /etc/rancher/rke2/join-token'
  fi
} > "$config"
if ! systemctl is-active --quiet "rke2-$role"; then
  curl -fsSL https://get.rke2.io -o /root/install-rke2.sh
  INSTALL_RKE2_TYPE="$role" INSTALL_RKE2_VERSION='v1.36.7+rke2r1' bash /root/install-rke2.sh
  systemctl enable --now "rke2-$role"
fi
NODE
done

remote 0 bash -s -- "${#ips[@]}" "$admin" <<'SERVER'
set -euo pipefail
export PATH=/var/lib/rancher/rke2/bin:$PATH KUBECONFIG=/etc/rancher/rke2/rke2.yaml
for ((n=0; n<60; n++)); do
  if [[ $(kubectl get nodes -o name | wc -l) -eq $1 ]]; then break; fi
  sleep 5
done
[[ $(kubectl get nodes -o name | wc -l) -eq $1 ]]
kubectl wait --for=condition=Ready nodes --all --timeout=600s
kubectl get nodes -o wide
cd /root
curl -fsSLO https://get.helm.sh/helm-v3.19.0-linux-amd64.tar.gz
echo 'a7f81ce08007091b86d8bd696eb4d86b8d0f2e1b9f6c714be62f82f96a594496  helm-v3.19.0-linux-amd64.tar.gz' | sha256sum -c -
tar xzf helm-v3.19.0-linux-amd64.tar.gz linux-amd64/helm
install linux-amd64/helm /usr/local/bin/helm
deploy() {
  helm upgrade --install "$@" --create-namespace --wait --timeout 15m
}
sed "s|ADMIN_CIDR|$2|" yaml/02-traefik.yaml > /root/traefik-values.yaml
for ((i=0; i<$1; i++)); do
  echo "          - 10.20.1.$((10+i))/32" >> /root/traefik-values.yaml
done
deploy traefik traefik --repo https://traefik.github.io/charts --version 43.3.0 -n traefik \
  -f /root/traefik-values.yaml
deploy cert-manager cert-manager --repo https://charts.jetstack.io --version v1.21.3 \
  -n cert-manager -f yaml/03-cert-manager.yaml
deploy rancher rancher --repo https://releases.rancher.com/server-charts/stable --version 2.16.0 \
  -n cattle-system -f yaml/04-rancher.yaml
deploy argocd argo-cd --repo https://argoproj.github.io/argo-helm --version 10.20.12 -n argocd -f yaml/05-argocd.yaml
kubectl -n argocd wait --for=create certificate/argocd-server-tls --timeout=180s
kubectl -n argocd wait --for=condition=Ready certificate/argocd-server-tls --timeout=300s
kubectl -n cattle-system get pods -o wide
kubectl -n argocd get pods -o wide
SERVER
