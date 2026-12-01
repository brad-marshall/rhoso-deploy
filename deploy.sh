#!/bin/bash

# Generate the opernstack service secrets
./scripts/generate-secret-openstack-service.sh

# Deploy openshift operators
oc apply -k ./01-operators

# Wait for nmstate

oc wait sub kubernetes-nmstate-operator -n openshift-nmstate --for=jsonpath='{.status.installedCSV}' --timeout=300s
oc wait csv -n openshift-nmstate \
  $(oc get sub kubernetes-nmstate-operator -n openshift-nmstate -o jsonpath='{.status.installedCSV}') \
  --for=jsonpath='{.status.phase}'=Succeeded --timeout=600s

# Wait for MetalLB CSV
oc wait sub metallb-operator-sub -n openshift-metallb --for=jsonpath='{.status.installedCSV}' --timeout=300s
oc wait csv -n openshift-metallb \
  $(oc get sub metallb-operator-sub -n openshift-metallb -o jsonpath='{.status.installedCSV}') \
  --for=jsonpath='{.status.phase}'=Succeeded --timeout=300s

# Wait for cert-manager CSV
oc wait sub openshift-cert-manager-operator -n openshift-cert-manager-operator --for=jsonpath='{.status.installedCSV}' --timeout=300s
oc wait csv -n openshift-cert-manager-operator \
  $(oc get sub openshift-cert-manager-operator -n openshift-cert-manager-operator -o jsonpath='{.status.installedCSV}') \
  --for=jsonpath='{.status.phase}'=Succeeded --timeout=300s

# Wait for OpenStack CSV
oc wait sub openstack-operator -n openstack-operators --for=jsonpath='{.status.installedCSV}' --timeout=300s
oc wait csv -n openstack-operators \
  $(oc get sub openstack-operator -n openstack-operators -o jsonpath='{.status.installedCSV}') \
  --for=jsonpath='{.status.phase}'=Succeeded --timeout=600s

# Deploy the underlying infrastructure
oc apply -k ./02-infra

oc wait openstack --all -n openstack-operators --for=condition=Ready --timeout=300s
oc wait nncp --all --for=condition=Available --timeout=300s
oc rollout status daemonset/speaker -n openshift-metallb --timeout=180s
oc wait issuer/openstack-internal -n openstack --for=condition=Ready --timeout=180s
oc wait deployment --all -n nfs-provisioner --for=condition=Available --timeout=180s

oc apply -k ./03-controlplane
# Wait for the control plane deploy to be ready, can take a while
oc wait openstackcontrolplane -n openstack --all --for=condition=Ready --timeout=1800s

# Deploy dataplane
#
# Create the ssh keys if they don't exist
# Ansible keys
./scripts/generate-ssh-keys.sh

read -n 1 -s -r -p "Press any key when ready to continue..."
echo

# Nova migration keys
./scripts/generate-nova-migration-ssh-keys.sh

oc apply -k ./04-dataplane


