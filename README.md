<p align="center">
  <img src="images/aap-automation-examples.png" alt="AAP Automation Examples" width="640">
</p>

# AAP automation examples

Working examples for Red Hat Ansible Automation Platform: event-driven self-healing
for Windows, security drift detection on RHEL, day-to-day Windows operations, building
Windows servers and clients, and a post-quantum cryptography (PQC) discovery demo.
Everything here has run against real Windows Server 2022, Windows 11, RHEL 9 and
RHEL 10 machines.

> **Examples, not a product.** This repository is not ready for production use. It
> holds examples for trying out use cases and as a starting point for your own
> automation. Review and adapt the content to your environment, your security
> requirements and your change process before you use it on production systems.
> Always start with check mode against test hosts.

The repository is an `ansible-creator` playbook project:

- **Playbooks** in the root are thin. They pick the hosts, map survey answers to
  variables and call a role. These are what the job templates run.
- **Roles** in the collection `example.automation`
  ([collections/ansible_collections/example/automation](collections/ansible_collections/example/automation))
  hold the logic. Each role has an argument spec, so AAP checks the input before
  anything runs.
- **`aap_config/`** holds AAP itself as code for `infra.aap_configuration`. It defines
  every job template, workflow, credential type and Event-Driven Ansible
  activation. See [Getting started](#getting-started).

## What is in it

### Event-driven operations (Windows)

Elastic alerts reach Event-Driven Ansible through Kafka. A triage job then decides,
per alert, whether to repair, treat it as a storm, ignore it as too old, or leave it as
unknown. The self-healing workflows try a repair. They close the Elastic case when the
repair works, and open a ServiceNow incident when it does not.

| Playbook | Role | What it does |
|---|---|---|
| windows_alert_triage.yml | alert_triage | Repair, storm, old or unknown, per alert; servers in a maintenance window are left alone |
| windows_alert_storm.yml | alert_storm | The same problem on many servers: one incident and one question to a person |
| windows_service_restart.yml | windows_service_restart | Restart an approved service |
| windows_iis_diagnose / remediate / verify.yml | windows_iis | IIS self-healing, including the HTTPS certificate |
| windows_disk_cleanup.yml, windows_disk_expand.yml | windows_disk | Free space, then grow the disk on OpenShift Virtualization (with approval above a limit) |
| windows_repair_done.yml, windows_repair_failed.yml | repair_outcome | Resolve or open the ServiceNow incident and update the Elastic case |
| windows_maintenance_window.yml | aap_api | Start or stop a maintenance window, so planned work starts no self-healing |
| windows_troubleshoot.yml | windows_troubleshoot | Users complain but nothing alerted: server, IIS logs and dependencies in one report |
| windows_simulate_failure.yml | windows_simulate | Break something on a test server, for demos and tests |

### RHEL security

| Playbook | Role | What it does |
|---|---|---|
| rhel_cis_drift_watch.yml | cis_drift, rsyslog_kafka_client | auditd watches on CIS-controlled settings; changes go to Kafka |
| rhel_cis_drift_remediate.yml | cis_drift | Check and repair only the areas and hosts that changed (OpenSCAP) |
| rhel_aide_watch.yml | aide, rsyslog_kafka_client | AIDE file integrity on a timer; new differences go to Kafka |
| rhel_aide_remediate.yml | aide | Reinstall changed package files, restore managed files, and let a person decide about the rest |
| rhel_protected_content.yml | protected_content | Example of a file that Ansible owns, and that AIDE restores |
| rhel_cis_drift_simulate.yml, rhel_aide_simulate.yml | cis_drift, aide | Make a change the way a person or an attacker would |

### Windows operations

| Playbook | Role | What it does |
|---|---|---|
| windows_health_check.yml | windows_health_check | CPU, memory, disks, services, pending reboot and events, as OK, WARNING or CRITICAL |
| windows_patch.yml | windows_patch | Patch in batches from WSUS, Windows Update or a share, and check that services run again |
| windows_certificates.yml | windows_certificate | Certificate lifecycle with AD CS or DigiCert: renew, bind to IIS, verify, export |
| windows_web_rolling_update.yml | windows_web_rolling_update, windows_web_content | One server at a time behind HAProxy: drain, deploy or patch, health check, back in |
| windows_local_groups.yml | windows_local_groups | AD groups in local Administrators and Remote Desktop Users |
| windows_software_uninstall.yml | windows_software_uninstall | Remove MSI-based software by name |
| windows_ad_users.yml, windows_ad_user_create.yml | ad_users | AD users from a file in Git, or one user from a request, with a home folder |

### Building Windows servers and clients

| Playbook | Role | What it does |
|---|---|---|
| windows_ad_join.yml | windows_ad_join | Join the domain, and rename in the same reboot |
| windows_time_sync.yml | windows_time_sync | The PDC emulator follows NTP, and the members follow the domain |
| windows_file_server.yml | windows_file_server | Data disk, a locked-down root, and shares with NTFS rules from group_vars |
| windows_software_repository.yml | windows_software_repository | Fill the software share from the catalog |
| windows_client_apps.yml | windows_client_apps | Standard apps from the share, Chrome as default browser, consumer apps removed, visual effects off |
| windows_wsus_server.yml, windows_wsus_client.yml | windows_wsus | WSUS with test and production rings, automatic approval and promotion |

The workflows *Windows - New server* and *Windows - New client* chain these steps
together.

### PQC readiness (demo only)

> **DEMO ONLY.** These examples are built on
> [pqc.ansible](https://github.com/ansible-tmm/pqc.ansible), an **unsupported community
> demo collection**. No certified collection is used for the PQC parts. The scores and
> compliance verdicts are indicative, not an assessment. Run them in their own
> execution environment ([execution-environments/pqc](execution-environments/pqc)) and
> on test hosts.

| Playbook | Role | What it does |
|---|---|---|
| pqc_discover.yml | pqc_readiness | Read-only crypto posture of RHEL and Windows, with CBOMs, profile verdicts, a web report and an Elastic case |
| pqc_remediate_rhel9.yml | pqc_readiness | Hybrid ML-KEM key exchange on RHEL 9 through the crypto-policy: dry run, apply, revert |

## Getting started

1. **Inventory.** Put your hosts in [inventory/hosts.yml](inventory/hosts.yml), or use
   your dynamic inventory with the same group names. Then change the values in
   [inventory/group_vars](inventory/group_vars): domain, file server shares, software
   catalog, WSUS and the web farm's load balancer.
2. **Execution environments.** Build
   [execution-environments/automation](execution-environments/automation) (everything
   except PQC) with `ansible-builder`, and push it to your registry.
3. **Configure AAP from Git.**

   > **Warning: this changes a shared platform.** `aap_configure.yml` makes AAP look
   > like `aap_config/`. An object that has the same name as one in the files is
   > **updated to match, without a question**: its fields, survey, credentials or
   > injectors are replaced. Credential types and execution environments are shared
   > by all organizations, so they can belong to other teams.
   >
   > - **Talk to the owner of the AAP platform before the first run.** Agree on the
   >   organization, the names and who owns what from then on.
   > - Run it against a test platform first, or in an organization of its own
   >   (`aap_org` in `aap_settings.yml`).
   > - The playbook has a guard. Before anything changes, it looks for objects with
   >   the same names and stops with a list of them. Rename yours in `aap_config/`, or,
   >   if the platform owner agrees that they may be replaced, run again with
   >   `-e aap_config_allow_update=true`. The job template *AAP - Configure from Git*
   >   sets that variable, because it only runs after the first run, when the objects
   >   are this repository's own.

   Change [aap_config/aap_settings.yml](aap_config/aap_settings.yml)
   (organization, Git URL, EE images). Copy `aap_config/vault.yml.example` to
   `aap_config/vault.yml`, fill it in and encrypt it with `ansible-vault`. Then run once:

   ```shell
   export AAP_HOSTNAME=https://aap.example.com AAP_USERNAME=admin AAP_PASSWORD=...
   ansible-navigator run aap_configure.yml --ask-vault-pass
   ```

   This creates the following in AAP:
   - the credential types and credentials
   - the execution environments
   - the project and the inventory from Git
   - all job templates with surveys, and all workflows
   - the Event-Driven Ansible project, decision environment and rulebook activations, turned off

   After that, the job template **AAP - Configure from Git** applies changes to
   `aap_config/` the same way. A pull request is then the change request for AAP too.

   > **Every run of this job changes the configuration of the platform.** It makes AAP
   > match what is in Git *now*, on the branch of the project. Its guard is off, so it
   > updates existing objects without stopping. A change that someone made by hand in
   > the AAP UI is overwritten.
   >
   > Before you run it, check:
   > - **What changed in `aap_config/`** since the last run (`git log` / `git diff`, or
   >   the pull request). Was it reviewed?
   > - **Which branch and commit the project has synced.** Is that the one you mean?
   > - **Whether anyone changed these objects by hand in AAP.** Move those changes into
   >   `aap_config/` first, or they are lost.
   > - **Whether jobs are running** that use the templates or credentials you change.
   > - **That the platform owner knows about it**, if the change touches shared objects
   >   (credential types, execution environments, credentials).
4. **Try it in check mode.** Every job template asks for the job type. Run
   *Windows - Health check*, *Windows - Patch* or *Windows - Certificates* in check
   mode against a test server first.
5. **Event-driven parts.** These need Kafka and the alert sources described in
   [docs/aap-setup.md](docs/aap-setup.md). When they are in place, set
   `aap_activations_enabled: true`.

[docs/aap-setup.md](docs/aap-setup.md) covers the following, for anyone who wants to
read what the configuration does or set it up by hand:
- every credential type
- the job templates
- the workflow diagrams
- the Event-Driven Ansible setup

## Platform-specific parts

The examples were built on Windows and RHEL virtual machines on **Red Hat OpenShift
Virtualization**, with HAProxy as the load balancer. Most of the content does not
depend on that. It talks to the operating system. A few parts talk to the platform,
though. If you use another hypervisor or cloud (VMware vSphere, Hyper-V, Nutanix,
Azure, AWS), replace those parts with tasks for your platform:

| Where | What is platform-specific | How to replace it |
|---|---|---|
| windows_disk, `expand` (*Windows - Disk expand*, disk self-healing workflow) | Grows the virtual disk through the OpenShift Virtualization API (`kubernetes.core`), then extends the partition in Windows | Add `tasks/expand_<provider>.yml` (for example with `vmware.vmware` or `azure.azcollection`) and set `windows_disk_provider`. The Windows part stays the same |
| *OpenShift Virtualization* credential and the `kubernetes.core` collection in the EE | Access to the cluster for the disk expansion | Use the credential and collection of your platform |
| windows_time_sync, `windows_time_sync_rtc_is_utc` | KVM/KubeVirt gives the VM a UTC clock | Leave it `false` on VMware and Hyper-V |
| windows_web_rolling_update, `windows_web_rolling_update_lb_provider` | Drains and enables servers in HAProxy | Add `tasks/lb_<provider>_read.yml`, `_set.yml`, `_wait_drained.yml` and `_wait_up.yml` for your load balancer (F5, NetScaler, ...) |
| inventory/hosts.yml | Static hosts | Use the dynamic inventory of your platform (vCenter, Azure, OpenShift Virtualization, CMDB) with the same group names |

Use the same approach for anything else that belongs to the platform rather than to
the guest, such as snapshots before patching.

## Conventions

- Certified and validated content first. Community collections are only used where
  nothing certified exists, and are marked where they are (`community.crypto` in the
  PQC demo).
- Check mode is honest. It reads the real state and shows what would change, and
  nothing changes. A second real run reports `changed=0`.
- Windows connects with a domain account over PSRP with Kerberos. Jobs that need a
  second machine (shares, the CA, LDAP) use `become` as SYSTEM, so no password is
  passed on.
- No secrets in Git. Secrets come from AAP credentials, or from the encrypted
  `aap_config/vault.yml`.
- Role variables carry the role name as prefix, so it is always clear where a value
  belongs.

## Linting

```shell
ansible-lint            # production profile, see .ansible-lint
```

Tested with ansible-lint 26.11 and ansible-core 2.16 to 2.20.
