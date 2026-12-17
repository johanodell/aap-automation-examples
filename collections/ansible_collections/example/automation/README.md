# example.automation

The roles behind the playbooks of [aap-automation-examples](../../../../README.md). The
collection sits next to the playbooks (`collections/ansible_collections`), so AAP finds
it without publishing it. Publish it to your private Automation Hub to reuse the roles
in other projects.

Each role validates its input with `meta/argument_specs.yml`. `ansible-doc -t role
example.automation.<role>` shows the variables. Entry points other than `main` are
called with `tasks_from`.

| Role | Entry points | Purpose |
|---|---|---|
| `aap_api` | `launch`, `maintenance_window`, `maintenance_windows_info`, `running_jobs_info` | Start a job template or workflow job template by name |
| `ad_users` | `main`, `create` | Keep OUs, groups and users in Active Directory as the data says |
| `aide` | `watch`, `remediate`, `simulate` | Run AIDE on a timer and send new differences to Kafka |
| `alert_storm` | `main` | Report an alert storm and hand the decision to a person |
| `alert_triage` | `main` | Decide what to do with Windows alerts before any self-healing starts |
| `cis_drift` | `watch`, `remediate`, `simulate` | Report changes to CIS-controlled files to Kafka |
| `elastic_case` | `main` | Keep an Elastic (Kibana) case up to date |
| `itsm_incident` | `main` | Keep a ServiceNow incident up to date |
| `pqc_readiness` | `linux`, `windows`, `report`, `remediate_rhel`, `remediate_report` | DEMO ONLY - read-only crypto posture of a RHEL host (unsupported pqc.ansible) |
| `protected_content` | `main` | Example content that Ansible manages and AIDE protects |
| `repair_outcome` | `failed`, `done` | Failure step of a self-healing workflow |
| `rsyslog_kafka_client` | `main` | Let rsyslog send to Kafka with mutual TLS |
| `windows_ad_join` | `main` | Join a Windows machine to Active Directory |
| `windows_certificate` | `main` | Inventory, renew, bind, verify and export the certificate of a Windows server |
| `windows_client_apps` | `main` | Standard applications and settings for Windows 10/11 clients |
| `windows_disk` | `cleanup`, `expand` | Free space on a Windows drive by removing files that are safe to delete |
| `windows_file_server` | `main` | A Windows file server with shares, NTFS rules and share permissions from data |
| `windows_health_check` | `main` | Read-only health report of a Windows server |
| `windows_iis` | `diagnose`, `remediate`, `verify` | Check IIS - service, HTTP and HTTPS with the certificate |
| `windows_local_groups` | `main` | Put AD groups in local groups and turn on Remote Desktop |
| `windows_patch` | `main` | Patch a Windows server from WSUS, Windows Update or a share |
| `windows_service_restart` | `main` | Restart an approved Windows service and verify it runs |
| `windows_simulate` | `main` | Cause a failure on a test server, to show the self-healing |
| `windows_software_repository` | `main` | Fill the software share from the catalog |
| `windows_software_uninstall` | `main` | Uninstall MSI-based software by display name |
| `windows_time_sync` | `main` | Correct time in a Windows domain (PDC to NTP, members to the domain) |
| `windows_troubleshoot` | `main` | Read-only troubleshooting of a Windows server when users complain but nothing alerted |
| `windows_web_content` | `main` | Deploy a version of the demo site of the web farm |
| `windows_web_rolling_update` | `main` | Update one server of a web farm without taking the site down |
| `windows_wsus` | `server`, `client` | WSUS server with update rings, automatic approval and promotion |

`pqc_readiness` is **demo only**. It is built on the unsupported community demo
collection `pqc.ansible`, and no certified collection is used.

Requirements: see `collections/requirements.yml` of the project (certified collections
from Automation Hub).
