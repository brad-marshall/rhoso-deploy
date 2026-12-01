#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KEY_DIR="${REPO_ROOT}/.ssh"
NAMESPACE="openstack"
SECRET_NAME="nova-migration-ssh-key"
KEY_FILE="${KEY_DIR}/${SECRET_NAME}"

if oc get secret "${SECRET_NAME}" -n "${NAMESPACE}" &>/dev/null; then
  echo "Secret '${SECRET_NAME}' already exists in namespace '${NAMESPACE}'. Nothing to do."
  exit 0
fi

mkdir -p "${KEY_DIR}"
chmod 700 "${KEY_DIR}"

if [[ ! -f "${KEY_FILE}" || ! -f "${KEY_FILE}.pub" ]]; then
  echo "Generating new ${SECRET_NAME} keypair in ${KEY_DIR}..."
  rm -f "${KEY_FILE}" "${KEY_FILE}.pub"
  ssh-keygen -q -f "${KEY_FILE}" -t ecdsa-sha2-nistp521 -N ''
  chmod 600 "${KEY_FILE}"
  chmod 644 "${KEY_FILE}.pub"
fi

oc create secret generic "${SECRET_NAME}" \
  --namespace "${NAMESPACE}" \
  --from-file=ssh-privatekey="${KEY_FILE}" \
  --from-file=ssh-publickey="${KEY_FILE}.pub" \
  --dry-run=client \
  --save-config \
  -o yaml | oc apply -f -
