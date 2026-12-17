# Setting up the examples in Ansible Automation Platform

This page describes what to create in AAP for the playbooks of this project. All of
it is also in [aap_config/](../aap_config) as code: `aap_configure.yml` creates it with
`infra.aap_configuration` (see the README). Read this page to understand it, or to set
it up by hand. Names in
quotes are the names the content looks for; change them in the role defaults if yours
differ.

## Project and execution environment

- One project pointing at this repository. AAP installs the collections in
  `collections/requirements.yml`; the roles in `collections/ansible_collections/example/automation`
  are found because the playbooks sit next to the `collections/` directory.
- In the organization's Galaxy credentials, list Automation Hub (published, validated)
  before Galaxy so certified collections win.
- An execution environment with `ansible.windows`, `microsoft.ad`, `microsoft.iis`,
  `servicenow.itsm`, `kubernetes.core` and `pypsrp`/`pykerberos` for Windows.

## Credential types

### Elastic Kibana (optional, for Elastic cases)

```yaml
# Input configuration
fields:
  - {id: kibana_url, type: string, label: Kibana URL}
  - {id: api_key, type: string, label: API key, secret: true}
  - {id: ca_cert, type: string, label: CA certificate (PEM), multiline: true}
  - {id: aap_url, type: string, label: AAP URL (links in the cases)}
required: [kibana_url, api_key]

# Injector configuration
file:
  template.ca: "{{ ca_cert }}"
extra_vars:
  elastic_kibana_url: "{{ kibana_url }}"
  elastic_api_key: "{{ api_key }}"
  elastic_ca_path: "{% if ca_cert %}{{ tower.filename.ca }}{% endif %}"
  aap_url: "{{ aap_url }}"
```

The API key needs the Kibana privilege *Cases: all* for the case owner (Observability
by default).

### Kafka for Event-Driven Ansible

```yaml
fields:
  - {id: kafka_host, type: string, label: Bootstrap host}
  - {id: kafka_port, type: string, label: Port}
  - {id: kafka_username, type: string, label: SCRAM user}
  - {id: kafka_password, type: string, label: SCRAM password, secret: true}
  - {id: kafka_ca, type: string, label: Cluster CA (PEM), multiline: true}
injectors:
  file:
    template.kafka_ca: "{{ kafka_ca }}"
  extra_vars:
    kafka_host: "{{ kafka_host }}"
    kafka_port: "{{ kafka_port }}"
    kafka_username: "{{ kafka_username }}"
    kafka_password: "{{ kafka_password }}"
```

The rulebook reads the CA as `eda.filename.kafka_ca`. The Kafka user needs read on the
topic `windows-alerts` and on consumer groups with the prefix `eda-`.

### Kafka client (mTLS) for the RHEL servers

rsyslog on the RHEL servers writes to Kafka with a client certificate from the
cluster's clients CA (role `rsyslog_kafka_client`). Give that user write access to the
topics `rhel-cis-drift` and `rhel-file-integrity` only.

```yaml
fields:
  - {id: kafka_bootstrap, type: string, label: Bootstrap host:port}
  - {id: kafka_ca_cert, type: string, label: Cluster CA (PEM), multiline: true}
  - {id: kafka_client_cert, type: string, label: Client certificate (PEM), multiline: true}
  - {id: kafka_client_key, type: string, label: Client key (PEM), multiline: true, secret: true}
injectors:
  extra_vars:
    kafka_bootstrap: "{{ kafka_bootstrap }}"
    kafka_ca_cert: "{{ kafka_ca_cert }}"
    kafka_client_cert: "{{ kafka_client_cert }}"
    kafka_client_key: "{{ kafka_client_key }}"
```

### Certificate export and DigiCert CertCentral (for the certificates)

```yaml
# "Certificate export" - the password of the exported PFX files
fields:
  - {id: export_password, type: string, label: PFX password, secret: true}
injectors:
  extra_vars:
    windows_certificate_export_password: "{{ export_password }}"
```

```yaml
# "DigiCert CertCentral" - only for windows_certificate_source: digicert
fields:
  - {id: api_key, type: string, label: API key, secret: true}
  - {id: organization_id, type: string, label: Organization ID}
injectors:
  extra_vars:
    windows_certificate_digicert_api_key: "{{ api_key }}"
    windows_certificate_digicert_org_id: "{{ organization_id }}"
```

### ServiceNow ITSM

```yaml
fields:
  - {id: host, type: string, label: Instance URL}
  - {id: username, type: string, label: Username}
  - {id: password, type: string, label: Password, secret: true}
injectors:
  env:
    SN_HOST: "{{ host }}"
    SN_USERNAME: "{{ username }}"
    SN_PASSWORD: "{{ password }}"
```

### AD join account and Windows login

Two username/password types. *AD join account* injects `windows_ad_join_user` and
`windows_ad_join_password` (an account that may join computers). *Windows login*
injects `windows_login_user` and `windows_login_password`. The PQC discovery uses it,
because its Machine credential is the RHEL one.

### Built-in types

- **Red Hat Ansible Automation Platform**: for the triage and the maintenance windows
  (they read and start jobs through the API). Use a user with execute on the
  templates below and admin on the inventory "Maintenance windows".
- **Machine**: a domain account (`user@DOMAIN.FQDN`) for the Windows servers.
- **OpenShift or Kubernetes API Bearer Token**: for the disk expansion.

## Inventory "Maintenance windows"

An empty inventory. `windows_maintenance_window.yml` adds one host per server with the
variables `maintenance_until`, `maintenance_reason` and `maintenance_by`. No job runs
against it.

## Job templates

| Name | Playbook | Credentials | Survey / prompt |
|---|---|---|---|
| Windows - Alert triage | windows_alert_triage.yml | AAP, Elastic, ServiceNow | prompt extra vars |
| Windows - Alert storm notice | windows_alert_storm.yml | Elastic, ServiceNow | prompt extra vars |
| Windows - Maintenance window | windows_maintenance_window.yml | AAP | vm_name, maintenance_action, maintenance_minutes, maintenance_reason |
| Windows - Restart service | windows_service_restart.yml | Machine, Elastic | vm_name, service_name |
| Windows - IIS diagnose | windows_iis_diagnose.yml | Machine, Elastic | vm_name |
| Windows - IIS remediate | windows_iis_remediate.yml | Machine, Elastic | vm_name |
| Windows - IIS verify | windows_iis_verify.yml | Machine, Elastic | vm_name |
| Windows - Disk cleanup | windows_disk_cleanup.yml | Machine, Elastic | vm_name, disk_drive |
| Windows - Disk expand | windows_disk_expand.yml | Machine, OpenShift, Elastic | vm_name, disk_drive |
| Windows - Repair failed | windows_repair_failed.yml | ServiceNow, Elastic | prompt extra vars |
| Windows - Repair done | windows_repair_done.yml | ServiceNow, Elastic | prompt extra vars |
| Windows - Troubleshoot | windows_troubleshoot.yml | Machine, Elastic | vm_name, complaint, lookback_hours, check_url, case_id |
| Windows - Simulate failure | windows_simulate_failure.yml | Machine | vm_name, simulate_failure, service_name, disk_mode |

### Windows operations

| Name | Playbook | Credentials | Survey / prompt |
|---|---|---|---|
| Windows - Health check | windows_health_check.yml | Machine | vm_name, health_incident |
| Windows - Patch | windows_patch.yml | Machine, AAP (optional) | vm_name, patch_source, patch_batch, patch_reject |
| Windows - Certificates | windows_certificates.yml | Machine, Certificate export, DigiCert (optional) | vm_name, cert_force_renew, cert_export_share |
| Windows - Web rolling update | windows_web_rolling_update.yml | Machine, AAP (optional) | web_action, web_version |
| Windows - Web content | windows_web_content.yml | Machine | web_version |
| Windows - Local groups | windows_local_groups.yml | Machine | vm_name |
| Windows - Uninstall software | windows_software_uninstall.yml | Machine | vm_name, software_name |
| AD - Users | windows_ad_users.yml | Machine (AD rights) | ad_users_password (password) |
| AD - Create user | windows_ad_user_create.yml | Machine (AD rights) | firstname, surname, password (password), groups_to_join, ticket, home_server |

Notes:

- **Patch** runs `serial` batches (default 50%) with `max_fail_percentage: 0`. Run it
  in check mode first: it lists the missing updates. `patch_source: share` installs
  `.msu` files from `windows_patch_share` (as the computer account).
- **Certificates**: `windows_certificate_source` (adcs or digicert) and the common
  name are inventory variables per group or host. For AD CS the template
  (`WebServer` by default) must allow *Enroll* for Domain Computers. For the export,
  Domain Computers need *create folder* on the share and only the consumers read.
  Schedule it daily; the artifact `cert_report` lists expiring certificates for a
  ServiceNow step.
- **Web rolling update**: the job's execution environment must reach the HAProxy
  runtime API (`windows_web_rolling_update_haproxy_host`, group_vars/web_farm.yml).
  The server names in the backend are the inventory names.
- **AD**: the job targets the first host of `domain_controllers`. Use an account
  delegated to the OU rather than a domain admin. The users live in
  `vars/ad_users.yml`: a pull request is the change request.

### Windows build

| Name | Playbook | Credentials | Survey / prompt |
|---|---|---|---|
| Windows - AD join | windows_ad_join.yml | Machine (local admin), AD join account | vm_name, new_hostname |
| Windows - Time sync | windows_time_sync.yml | Machine | vm_name |
| Windows - File server | windows_file_server.yml | Machine | vm_name |
| Windows - Software repository | windows_software_repository.yml | Machine | vm_name, skip_download |
| Windows - Client apps | windows_client_apps.yml | Machine | vm_name, windows_client_apps_install |
| Windows - WSUS server | windows_wsus_server.yml | Machine | vm_name, promote_after_days |
| Windows - WSUS client | windows_wsus_client.yml | Machine | vm_name, wsus_ring |

### PQC (demo only - unsupported pqc.ansible, PQC EE)

| Name | Playbook | Credentials | Survey / prompt |
|---|---|---|---|
| PQC - Discover (demo) | pqc_discover.yml | Machine (RHEL), Windows login, Elastic | pqc_linux_hosts, pqc_windows_hosts, pqc_as_of |
| PQC - Remediate RHEL 9 (demo) | pqc_remediate_rhel9.yml | Machine (RHEL), Elastic | vm_name, pqc_mode, pqc_serial |

### RHEL security

| Name | Playbook | Credentials | Survey / prompt |
|---|---|---|---|
| RHEL - CIS drift watch | rhel_cis_drift_watch.yml | Machine (become), Kafka client | vm_name, cis_watch_state |
| RHEL - CIS drift remediate | rhel_cis_drift_remediate.yml | Machine (become), Elastic | vm_name, cis_area, cis_mode; prompt extra vars |
| RHEL - CIS drift simulate | rhel_cis_drift_simulate.yml | Machine (become) | vm_name, cis_simulate |
| RHEL - AIDE watch | rhel_aide_watch.yml | Machine (become), Kafka client | vm_name, aide_state, aide_interval |
| RHEL - AIDE remediate | rhel_aide_remediate.yml | Machine (become), Elastic | prompt extra vars (vm_name, aide_action, aide_event_body) |
| RHEL - AIDE simulate | rhel_aide_simulate.yml | Machine (become) | vm_name, aide_change |
| RHEL - Protected content | rhel_protected_content.yml | Machine (become) | vm_name |

The CIS repair runs as the automation account. The watch ignores that account
(`cis_drift_ignore_users`), so a repair does not start the next one.

Templates started by the triage or a workflow need *Prompt on launch* for extra vars
(or a survey with the same variables), and the inventory with the Windows servers.

Put a notification template (Slack, Teams, e-mail) on *Alert storm notice* and
*Repair failed*: their message can use `{{ job.artifacts.slack_text }}`.

## Workflows

```text
Windows - service self-healing
  Restart service ──success──> Repair done
                  └─failure──> Repair failed

Windows - IIS self-healing
  IIS diagnose ──success──────────────────────────────> Repair done
               └─failure──> IIS remediate ──> IIS verify ──success──> Repair done
                                                         └─failure──> Repair failed

Windows - disk self-healing
  Disk cleanup ──success──> Repair done
               └─failure──> Disk expand ──success──> Repair done
                                        └─failure──> Disk expand (disk_expand_approval_check: true)
                                                       └─success──> Approval ──approve──> Disk expand (disk_expand_approved: true)
                                                       └─failure──> Repair failed

Windows - alert storm
  Alert storm notice ──> Approval ──approve──> Alert triage (triage_approved: true)
                                  └─deny─────> Maintenance window (maintenance_action: start)

Windows - New server
  AD join ──> Time sync ──> WSUS client ──> Local groups ──> Health check

Windows - New client
  AD join ──> Client apps ──> WSUS client

PQC - Remediate RHEL 9 with approval (demo)
  Remediate (dry_run) ──> Approval ──> Remediate (apply) ──> Discover

RHEL - AIDE file integrity
  AIDE remediate (aide_action: restore) ──failure──> Approval ──approve──> AIDE remediate (aide_action: accept)
                                                              └─deny/timeout─> AIDE remediate (aide_action: reject)
```

The repair jobs publish `repair_failed` and `repair_done` with `set_stats`; the last
nodes read them as extra vars.

## Event-Driven Ansible

- A project for this repository, a decision environment with `ansible.eda` (the
  default one has it).
- Rulebook activations for `windows_alerts.yml`, `rhel_cis_drift.yml` and
  `rhel_file_integrity.yml`, each with the Kafka credential and an AAP
  credential that can start the template or workflow it names.
- The Kibana rules write their alerts to an index (Index connector); Logstash reads the
  index and writes each alert as JSON to the topic `windows-alerts`. Any producer that
  writes the same JSON works.
