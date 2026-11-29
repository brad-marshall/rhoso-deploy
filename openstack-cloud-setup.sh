#!/bin/bash

# Need to convert this to a Job - look at post-deployment overlay in Kustomize
#
# Add openstack cloud setup stuff here
#oc exec -it pod/openstackclient -n openstack -- openstack volume type create nfs

oc exec -it pod/openstackclient -n openstack -- bash -c "openstack volume type show nfs >/dev/null 2>&1 || openstack volume type create nfs"
oc exec -it pod/openstackclient -n openstack -- openstack volume type set --property volume_backend_name=nfs nfs

