# LDAP Setup

```
# Add the group as admin for the ldap domain                              
$ openstack role add --group "rhoso-admin" --group-domain IDM --domain IDM admin
# Add the group as admin for the admin project in the Default domain      
$ openstack role add --group "rhoso-admin" --group-domain IDM --project admin     --project-domain Default     admin
```

