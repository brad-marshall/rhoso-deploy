# Setup External Networks

```
# Create external network
openstack network create lab-ext \
  --external \
  --share \
  --provider-network-type flat \
  --provider-physical-network datacentre

# Create external subnet
openstack subnet create lab-ext-subnet \
  --network lab-ext \
  --subnet-range <your-ctlplane-cidr> \
  --gateway <your-ctlplane-gateway> \
  --allocation-pool start=<first-free-ip>,end=<last-free-ip> \
  --dns-nameserver <your-dns-ip>

# Wire up router for floating IPs
openstack router create lab-router
openstack router set lab-router --external-gateway lab-ext
openstack router add subnet lab-router <private-subnet-name>
```

## Validation

On compute node:
```
ovs-vsctl get open . external-ids
# Expected: ovn-bridge-mappings="datacentre:br-ex", ovn-cms-options="enable-chassis-as-gateway"


# On Openshift
oc exec -n openstack ovsdbserver-sb-0 -- ovn-sbctl list Chassis
# Expected: compute chassis lists options: {enable-chassis-as-gateway="true", ...}
```

