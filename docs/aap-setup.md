# Setting up the examples in Ansible Automation Platform

This page describes what to create in AAP for the playbooks of this project. Names in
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

### Built-in types

- **Red Hat Ansible Automation Platform**: for the triage and the maintenance windows
  (they read and start jobs through the API). Use a user with execute on the
  templates below and admin on the inventory "Maintenance windows".
- **ServiceNow ITSM**: environment `SN_HOST`, `SN_USERNAME`, `SN_PASSWORD`.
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
```

The repair jobs publish `repair_failed` and `repair_done` with `set_stats`; the last
nodes read them as extra vars.

## Event-Driven Ansible

- A project for this repository, a decision environment with `ansible.eda` (the
  default one has it).
- A rulebook activation for `windows_alerts.yml` with the Kafka credential and an AAP
  credential that can start *Windows - Alert triage*.
- The Kibana rules write their alerts to an index (Index connector); Logstash reads the
  index and writes each alert as JSON to the topic `windows-alerts`. Any producer that
  writes the same JSON works.
