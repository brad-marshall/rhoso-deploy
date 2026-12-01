# Pre-Provisioned Dataplane Checklist

• OS & Subscriptions: RHEL 9.x installed, registered via subscription-manager, and repositories enabled for RHOSO (plus ansible-core / RHEL repos).
• Control Plane Network Reachability: Each RHEL compute node must already have an IP on the ctlplane network and be reachable from the OpenShift worker nodes (where the OpenStackAnsibleEE runner pods execute).
• SSH Access & Sudo: A dedicated user (e.g., cloud-admin or zuul) configured with passwordless sudo and the public key matching your dataplane-ansible-ssh-private-key-secret in OpenShift.
• Host-Level Network Interfaces: Document whether the RHEL nodes already have their VLAN sub-interfaces/bridges created, or if RHOSO's os-net-config Ansible role will configure them during OpenStackDataPlaneDeployment.




## More Details on the deployment
Here is the minimal, exact checklist to prep that redeployed RHEL compute node so Stage 4 (OpenStackDataPlaneNodeSet) runs cleanly on the first pass:

1. Base OS & Access Prerequisites on the Reinstalled RHEL Compute Node
Install minimal RHEL 9.4/9.6 and configure its primary ctlplane interface (or LACP bond + native ctlplane IP) on your 10.76.23.0/24 network (outside your .45–.49 pod range and matching the fixed IP you will assign in OpenStackDataPlaneNodeSet.spec.nodes).

Verification: From your OpenShift nodes (or bastion), ping -c 3 <compute-ctlplane-ip> succeeds with 0% packet loss.

Create the EDPM Ansible user (typically cloud-admin) with passwordless sudo and your SSH public key:

Bash
useradd -m -s /bin/bash cloud-admin
echo "cloud-admin ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/cloud-admin
chmod 0440 /etc/sudoers.d/cloud-admin
mkdir -p /home/cloud-admin/.ssh
# Paste the public key matching your `dataplane-ansible-ssh-private-key-secret`
chmod 700 /home/cloud-admin/.ssh && chmod 600 /home/cloud-admin/.ssh/authorized_keys
chown -R cloud-admin:cloud-admin /home/cloud-admin/.ssh
Verification: ssh -i <private-key> cloud-admin@<compute-ctlplane-ip> "sudo whoami" returns root.

Register RHEL and enable the RHOSO 18 repositories (if not using an internal Satellite/mirror via OpenStackDataPlaneNodeSet):

Bash
subscription-manager register --org=<org> --activationkey=<key>
subscription-manager release --set=9.4   # or 9.6 for newer RHOSO 18.x
subscription-manager repos --disable=* \
  --enable=rhel-9-for-x86_64-baseos-eus-rpms \
  --enable=rhel-9-for-x86_64-appstream-eus-rpms \
  --enable=rhel-9-for-x86_64-highavailability-eus-rpms \
  --enable=openstack-18.0-for-rhel-9-x86_64-rpms \
  --enable=fast-datapath-for-rhel-9-x86_64-rpms
Verification: dnf repolist lists all 5 repositories cleanly without subscription or entitlement errors.

2. Wire the Compute Node into Your Stage 2 & Stage 4 Kustomize Manifests
Before applying Stage 4, confirm these four items align across your YAML:

SSH Secret (dataplane-ansible-ssh-private-key-secret): Stored in openstack namespace with ssh-privatekey matching the public key on cloud-admin, plus authorized_keys if needed.

Pull Secret / Registry Auth (pull-secret or edpm-container-registry): Configured so the compute node can pull registry.redhat.io/rhoso/* containers during OpenStackDataPlaneDeployment.

NetConfig (stages/02-networking): Includes a static or reserved entry (or range) for the compute node's IPs on ctlplane, internalapi, storage, and tenant (remembering your ctlplane pods now use .45–.49, so keep the compute node's ctlplane IP outside .45–.49).

OpenStackDataPlaneNodeSet (stages/04-dataplane): Sets preProvisioned: true, ansibleUser: cloud-admin, ansibleHost: <compute-ctlplane-ip>, and your nic-config Jinja2 template matching your 2-NIC LACP bond + VLAN layout.


## Bond Configuration

When you have the system http booting from the iso, change to the console by hitting ctrl-alt=F6.

If you're connected via the KVM console, you will have to go to Send Keys, and select either left or right ctrl and alt, then hit F2.  Don't forget to unlick tthese so you can type.

Then in the console:

```
# Check the status of the interfaces
nmcli con show
nmcli dev status

# Delete the auto generated profiles
nmcli con delete "<profile-1>" "<profile-2>"

# Create the bonds, replacing the mode and interface names with the correct ones
nmcli con add type bond ifname bond0 con-name bond0 bond.options "mode=active-backup,miimon=100"
nmcli con add type ethernet ifname ens2f0 con-name bond0-port1 controller bond0
nmcli con add type ethernet ifname ens2f1 con-name bond0-port2 controller bond0

# Set the IP
nmcli con mod bond0 ipv4.method manual ipv4.addresses 10.0.0.50/24 ipv4.gateway 10.0.0.1 ipv4.dns 10.0.0.10 autoconnect yes

# Bring up the bond and verify it
nmcli con up bond0
cat /proc/net/bonding/bond0
```

Then hit ctl-alt-F6 to get back to the GUI.  Don't forget the send keys if you're on the BMC.

## Sudoers

The user you are using to deploy the dataplane needs full sudo with no password:

Run `visudo -f /etc/sudoers.d/username` and put the following in the file.

```
<username> ALL=(ALL:ALL) NOPASSWD: ALL
```

Confirm the user can run sudo with no password.


## Deployment

Once it is deploying:

```
# See the logs from the deployment
oc logs -n openstack -f -l app=openstackansibleee --tail=20 --max-log-requests=20

# Add a timestamp to the logs
oc logs -n openstack -f --timestamps $(
  oc get pods -n openstack -l app=openstackansibleee -o json \
  | jq -r '.items | max_by(.metadata.creationTimestamp) | .metadata.name'
)

```

Once its done, for the data plane checks:

```
oc rsh -n openstack openstackclient openstack compute service list --service nova-compute
oc rsh -n openstack openstackclient openstack network agent list
oc rsh -n openstack nova-cell0-conductor-0 nova-manage cell_v2 list_hosts

# If there's no hosts in the cell
$ oc rsh -n openstack nova-cell1-conductor-0 nova-manage cell_v2 discover_hosts --verbose
Found 2 cell mappings.
Skipping cell0 since it does not contain hosts.
Getting computes from cell 'cell1': 1c1061db-7801-40fb-96a5-f0b3d271f533
Checking host mapping for compute host 'compute1.ctlplane.rhoso.rhlab.local': 12d3d8b9-95f1-4497-8130-67dc481d2f42
Creating host mapping for compute host 'compute1.ctlplane.rhoso.rhlab.local': 12d3d8b9-95f1-4497-8130-67dc481d2f42
Found 1 unmapped computes in cell: 1c1061db-7801-40fb-96a5-f0b3d271f533

# Validate it is in the cell
$ oc rsh -n openstack nova-cell1-conductor-0 nova-manage cell_v2 list_hosts
Modules with known eventlet monkey patching issues were imported prior to eventlet monkey patching: urllib3. This warning can usually be ignored if the caller is only importing and not executing nova code.
+-----------+--------------------------------------+-------------------------------------+
| Cell Name | Cell UUID | Hostname |
+-----------+--------------------------------------+-------------------------------------+
| cell1 | 1c1061db-7801-40fb-96a5-f0b3d271f533 | compute1.ctlplane.rhoso.rhlab.local |
+-----------+--------------------------------------+-------------------------------------+

# Double check the placement provider:
$ oc rsh -n openstack openstackclient openstack resource provider list
```
