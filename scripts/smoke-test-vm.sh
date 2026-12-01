#!/usr/bin/env bash
set -euo pipefail

NAMESPACE="${NAMESPACE:-openstack}"
CLIENT_POD="${CLIENT_POD:-openstackclient}"
FLAVOR_NAME="m1.nano"
IMAGE_NAME="cirros-0.6.2"
IMAGE_URL="https://download.cirros-cloud.net/0.6.2/cirros-0.6.2-x86_64-disk.img"
NET_NAME="smoke-private-net"
SUBNET_NAME="smoke-private-subnet"
ROUTER_NAME="smoke-router"
KEY_NAME="smoke-key"
VM_NAME="smoke-test-vm"
DNS_SERVER="${DNS_SERVER:-172.16.20.80}"

KEEP_RESOURCES=false
TARGET_HOST=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --keep) KEEP_RESOURCES=true; shift ;;
    --host) TARGET_HOST="$2"; shift 2 ;;
    *) echo "Usage: $0 [--keep] [--host <compute-fqdn>]"; exit 1 ;;
  esac
done

osc() {
  oc rsh -n "${NAMESPACE}" "${CLIENT_POD}" openstack "$@"
}

cleanup() {
  if [[ "${KEEP_RESOURCES}" == "true" ]]; then
    echo -e "\n[--keep set] Leaving ${VM_NAME} and smoke network resources intact for debugging."
    return
  fi
  echo -e "\n=== Cleaning up smoke-test resources ==="
  osc server delete "${VM_NAME}" &>/dev/null || true
  osc router remove subnet "${ROUTER_NAME}" "${SUBNET_NAME}" &>/dev/null || true
  osc router delete "${ROUTER_NAME}" &>/dev/null || true
  osc network delete "${NET_NAME}" &>/dev/null || true
  osc keypair delete "${KEY_NAME}" &>/dev/null || true
}
trap cleanup EXIT

echo "=== 1. Ensuring flavor (${FLAVOR_NAME}) and image (${IMAGE_NAME}) ==="
osc flavor show "${FLAVOR_NAME}" &>/dev/null || \
  osc flavor create --ram 128 --disk 1 --vcpus 1 "${FLAVOR_NAME}" >/dev/null

if ! osc image show "${IMAGE_NAME}" &>/dev/null; then
  echo "Uploading ${IMAGE_NAME} to Glance..."
  oc rsh -n "${NAMESPACE}" "${CLIENT_POD}" bash -c "
    curl -fLs -o /tmp/cirros.img '${IMAGE_URL}'
    openstack image create '${IMAGE_NAME}' \
      --file /tmp/cirros.img \
      --disk-format qcow2 \
      --container-format bare \
      --public >/dev/null
    rm -f /tmp/cirros.img
  "
fi

echo "=== 2. Ensuring tenant network, router, SG rules, and keypair ==="
osc network show "${NET_NAME}" &>/dev/null || osc network create "${NET_NAME}" >/dev/null
osc subnet show "${SUBNET_NAME}" &>/dev/null || \
  osc subnet create --network "${NET_NAME}" \
    --subnet-range 192.168.100.0/24 \
    --gateway 192.168.100.1 \
    --dns-nameserver "${DNS_SERVER}" \
    "${SUBNET_NAME}" >/dev/null

if ! osc router show "${ROUTER_NAME}" &>/dev/null; then
  osc router create "${ROUTER_NAME}" >/dev/null
  osc router add subnet "${ROUTER_NAME}" "${SUBNET_NAME}" >/dev/null
fi

osc security group rule create --proto icmp default &>/dev/null || true
osc security group rule create --proto tcp --dst-port 22 default &>/dev/null || true
osc keypair show "${KEY_NAME}" &>/dev/null || osc keypair create "${KEY_NAME}" >/dev/null

echo "=== 3. Booting ${VM_NAME} ==="
osc server delete "${VM_NAME}" &>/dev/null || true

CREATE_ARGS=(
  --flavor "${FLAVOR_NAME}"
  --image "${IMAGE_NAME}"
  --network "${NET_NAME}"
  --key-name "${KEY_NAME}"
  --wait
)
[[ -n "${TARGET_HOST}" ]] && CREATE_ARGS+=(--host "${TARGET_HOST}")

osc server create "${CREATE_ARGS[@]}" "${VM_NAME}" >/dev/null

echo "=== 4. Instance status & placement ==="
osc server show "${VM_NAME}" -c status -c OS-EXT-SRV-ATTR:host -c addresses

echo -e "\n=== 5. Console log tail (verifying DHCP & metadata) ==="
sleep 6
CONSOLE_LOG=$(osc console log show smoke-test-vm)
if echo "$CONSOLE_LOG" | grep -Eq "leased [0-9]+\.[0-9]+\.[0-9]+\.[0-9]+|offered [0-9]+\.[0-9]+\.[0-9]+\.[0-9]+|lease of"; then
  echo "[OK] DHCP lease verified in console log."
else
  echo "[WARN] smoke-test-vm is ACTIVE, but DHCP markers were not seen."
fi

if echo "$CONSOLE_LOG" | grep -Eq "169\.254\.169\.254|cirros-ds.*up|login:"; then
  echo "[OK] CirrOS boot and network/metadata setup verified."
fi
