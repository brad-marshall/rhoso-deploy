#!/usr/bin/env bash
set -euo pipefail

NAMESPACE="${NAMESPACE:-openstack}"
DEPLOYMENT_NAME="${DEPLOYMENT_NAME:-data-plane-deploy}"
NODESET_NAME="${NODESET_NAME:-openstack-worker-nodes}"
CONDUCTOR_POD="${CONDUCTOR_POD:-nova-cell1-conductor-0}"
CLIENT_POD="${CLIENT_POD:-openstackclient}"

echo "=== 1. OpenShift Data Plane CRDs ==="
oc get openstackdataplanedeployment "${DEPLOYMENT_NAME}" -n "${NAMESPACE}"
oc get openstackdataplanenodeset "${NODESET_NAME}" -n "${NAMESPACE}"

echo -e "\n=== 2. Nova Compute Services ==="
oc rsh -n "${NAMESPACE}" "${CLIENT_POD}" openstack compute service list --service nova-compute

echo -e "\n=== 3. OVN Network Agents ==="
oc rsh -n "${NAMESPACE}" "${CLIENT_POD}" openstack network agent list

echo -e "\n=== 4. Nova Cell1 Host Mapping ==="
HOSTS_OUT=$(oc rsh -n "${NAMESPACE}" "${CONDUCTOR_POD}" nova-manage cell_v2 list_hosts 2>/dev/null)
if ! grep -q "cell1" <<< "${HOSTS_OUT}"; then
  echo "No hosts mapped in cell1 yet — running discover_hosts..."
  oc rsh -n "${NAMESPACE}" "${CONDUCTOR_POD}" nova-manage cell_v2 discover_hosts --verbose
  oc rsh -n "${NAMESPACE}" "${CONDUCTOR_POD}" nova-manage cell_v2 list_hosts
else
  echo "${HOSTS_OUT}"
fi

echo -e "\n=== 5. Placement Resource Providers ==="
oc rsh -n "${NAMESPACE}" "${CLIENT_POD}" openstack resource provider list
