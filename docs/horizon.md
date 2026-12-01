# Horizon Dashboard

To get the route for horizon:

```
$ oc get route -n openstack -l osctlplane-service=horizon
```

Go to that URL, accept the SSL cert warnings, and you should be good.

If you want to look at the console, click on it, and then follow the url it gives about unable to connect.  The issue is that you need to trust the certificate.

The hostname should be something like `nova-novncproxy-cell1-openstack.apps.<cluster-domain>`.

