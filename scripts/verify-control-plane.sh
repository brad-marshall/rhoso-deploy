#!/usr/bin/env bash
set -euo pipefail

NAMESPACE="${NAMESPACE:-openstack}"
CONTROLPLANE_NAME="${CONTROLPLANE_NAME:-openstack-control-plane}"
CLIENT_POD="${CLIENT_POD:-openstackclient}"
FAILURES=0

pass() { echo "[PASS] $*"; }
fail() { printf '[FAIL] %b\n' "$*" >&2; FAILURES=$((FAILURES + 1)); }

echo "=== 1. OpenStackControlPlane CRD Status ==="
oc get openstackcontrolplane "${CONTROLPLANE_NAME}" -n "${NAMESPACE}"
CP_READY=$(oc get openstackcontrolplane "${CONTROLPLANE_NAME}" -n "${NAMESPACE}" \
  -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || echo "Unknown")
if [[ "${CP_READY}" == "True" ]]; then
  pass "OpenStackControlPlane '${CONTROLPLANE_NAME}' Ready=True"
else
  fail "OpenStackControlPlane '${CONTROLPLANE_NAME}' Ready=${CP_READY}"
fi

echo -e "\n=== 2. Sub-Service Operator Conditions ==="
oc get openstackcontrolplane "${CONTROLPLANE_NAME}" -n "${NAMESPACE}" \
  -o jsonpath='{range .status.conditions[*]}{.type}{"\t"}{.status}{"\t"}{.message}{"\n"}{end}' | column -t -s $'\t'

NOT_READY=$(oc get openstackcontrolplane "${CONTROLPLANE_NAME}" -n "${NAMESPACE}" \
  -o jsonpath='{range .status.conditions[?(@.status!="True")]}{.type}={.status} ({.message}); {end}' 2>/dev/null || true)
if [[ -z "${NOT_READY}" ]]; then
  pass "All control-plane sub-service conditions are True"
else
  fail "Degraded control-plane conditions: ${NOT_READY}"
fi

echo -e "\n=== 3. MariaDB / Galera & RabbitMQ Backends ==="
oc get galera,rabbitmqcluster -n "${NAMESPACE}" 2>/dev/null || true

UNREADY_BACKENDS=$(oc get galera,rabbitmqcluster -n "${NAMESPACE}" \
  -o jsonpath='{range .items[*]}{.kind}/{.metadata.name}: Ready={.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null \
  | grep -v "Ready=True" || true)
if [[ -z "${UNREADY_BACKENDS}" ]]; then
  pass "All Galera and RabbitMQ clusters report Ready=True"
else
  fail "Unready backend clusters: ${UNREADY_BACKENDS}"
fi

echo -e "\n=== 4. Non-Running / Crashed Control-Plane Pods ==="
# Exclude historical data-plane Ansible EE Job pods (app=openstackansibleee)
BAD_PODS=$(oc get pods -n "${NAMESPACE}" -l 'app!=openstackansibleee' --no-headers \
  | awk '$3 != "Running" && $3 != "Completed" {print $1 " (" $3 ")"}')
if [[ -z "${BAD_PODS}" ]]; then
  pass "No control-plane pods stuck in Pending, CrashLoopBackOff, or Error"
else
  fail "Unhealthy control-plane pods detected:\n${BAD_PODS}"
fi

echo -e "\n=== 5. OpenStackClient & Keystone Service Catalog ==="
if oc wait --for=condition=Ready "pod/${CLIENT_POD}" -n "${NAMESPACE}" --timeout=10s &>/dev/null; then
  oc rsh -n "${NAMESPACE}" "${CLIENT_POD}" openstack endpoint list --interface public -c "Service Name" -c "Service Type" -c Enabled -c URL
  pass "Keystone authentication and public endpoint catalog succeeded"
else
  fail "Pod '${CLIENT_POD}' is not Ready"
fi

echo -e "\n=== 6. Control-Plane Nova Services & OVN DB Pods ==="
oc rsh -n "${NAMESPACE}" "${CLIENT_POD}" openstack compute service list \
  | grep -v "nova-compute" || true
echo ""
oc get pods -n "${NAMESPACE}" -l 'service in (neutron,ovn-northd,ovsdbserver-nb,ovsdbserver-sb)'

if [[ "${FAILURES}" -gt 0 ]]; then
  echo -e "\nControl plane verification finished with ${FAILURES} failure(s)." >&2
  exit 1
fi

echo -e "\nControl plane verification passed."
