#!/bin/bash

oc create secret generic redhat-registry --from-literal edpm_container_registry_logins='{"registry.redhat.io": {"<service-account>": "<service-secret>"}}'

