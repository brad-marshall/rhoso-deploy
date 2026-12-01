#!/bin/bash

oc rsh -n openstack openstackclient openstack server delete smoke-test-vm
oc rsh -n openstack openstackclient openstack router remove subnet smoke-router smoke-private-subnet
oc rsh -n openstack openstackclient openstack router delete smoke-router
oc rsh -n openstack openstackclient openstack network delete smoke-private-net
