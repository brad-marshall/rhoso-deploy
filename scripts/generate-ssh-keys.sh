#!/usr/bin/env bash
set -euo pipefail

# Configuration
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SSH_DIR="${REPO_ROOT}/.ssh"
KEY_NAME="rhoso-dataplane"
PRIVATE_KEY="${SSH_DIR}/${KEY_NAME}"
PUBLIC_KEY="${PRIVATE_KEY}.pub"

NAMESPACE="openstack"
SECRET_NAME="dataplane-ansible-ssh-private-key-secret"
ANSIBLE_USER="${ANSIBLE_USER:-cloud-admin}"

echo "==> Checking local SSH keys in ${SSH_DIR}..."
mkdir -p "${SSH_DIR}"
chmod 700 "${SSH_DIR}"

if [[ -f "${PRIVATE_KEY}" && -f "${PUBLIC_KEY}" ]]; then
    echo "    [OK] Existing keypair found (${PRIVATE_KEY}). Skipping generation."
else
    echo "    [NEW] Generating new ED25519 keypair..."
    ssh-keygen -t ed25519 -f "${PRIVATE_KEY}" -N "" -C "rhoso-dataplane-poc" >/dev/null
    chmod 600 "${PRIVATE_KEY}"
    chmod 644 "${PUBLIC_KEY}"
    echo "    [OK] Keypair generated."
fi

echo "==> Verifying OpenShift connection and '${NAMESPACE}' namespace..."
if ! oc get namespace "${NAMESPACE}" >/dev/null 2>&1; then
    echo "    [ERROR] Cannot reach OpenShift or namespace '${NAMESPACE}' does not exist."
    echo "    Please log in with 'oc login' and ensure the '${NAMESPACE}' namespace is created."
    exit 1
fi

echo "==> Applying OpenShift Secret '${SECRET_NAME}' in namespace '${NAMESPACE}'..."
oc create secret generic "${SECRET_NAME}" \
    --from-file=ssh-privatekey="${PRIVATE_KEY}" \
    --from-file=ssh-publickey="${PUBLIC_KEY}" \
    -n "${NAMESPACE}" \
    --dry-run=client -o yaml | oc apply -f -

echo ""
echo "=========================================================================="
echo " NEXT STEPS: Authorize this key on your RHEL 9.6 compute node(s)"
echo "=========================================================================="
echo "1. Copy the public key to each compute node:"
echo "   ssh-copy-id -i ${PUBLIC_KEY} ${ANSIBLE_USER}@<COMPUTE_NODE_IP>"
echo ""
echo "2. Verify passwordless SSH and sudo access before deploying the DataPlane:"
echo "   ssh -i ${PRIVATE_KEY} ${ANSIBLE_USER}@<COMPUTE_NODE_IP> 'sudo whoami'"
echo ""
echo "Public key fingerprint (for reference):"
ssh-keygen -lf "${PUBLIC_KEY}"
echo "=========================================================================="
