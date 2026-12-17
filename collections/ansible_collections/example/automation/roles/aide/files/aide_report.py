#!/usr/bin/python3
"""AIDE check with a verdict per difference.

aide-report            run aide --check, print JSON:
                       {"rc": 5, "entries": [{"path", "change", "ftype", "summary",
                                              "package", "verdict"}, ...]}
aide-report --event    the same check, for the systemd timer: when the differences
                       are not the ones reported last time, log one line with the
                       counts to syslog (ident aide-check -> rsyslog -> Kafka)
aide-report --managed PATH ...
                       these files are managed by Ansible: verdict managed, not review
aide-report --deployed PATH ...
                       the tasks that write these files have just run: a difference that is
                       left is new content from Git (verdict update)
aide-report --remember remember the current differences as reported (no syslog line)

change   added | removed | changed
verdict  restore  a file of a package that no longer matches the package
                  (dnf reinstall puts it back)
         update   a file of a package that matches the package: a package update
         managed  Ansible manages it (the caller says so, the list is in Git): the
                  tasks that write it put it back
         review   no package owns it, or it is a package's config file: a person decides
Installed as /usr/local/libexec/aide-report by the role aide (watch); the remediation
runs the same file from the role.
"""
import hashlib
import json
import os
import subprocess
import sys
import syslog

STATE = "/var/lib/aide/last-reported"
MAX_ENTRIES = 500


def aide_check():
    p = subprocess.run(["aide", "--check"], capture_output=True, text=True)
    if p.returncode > 7:      # 0-7: bit mask added/removed/changed; above: errors
        sys.exit("aide --check failed (rc %d): %s" % (p.returncode, p.stderr.strip()[-500:]))
    if p.returncode == 0:
        return 0, {}
    out = p.stdout
    return p.returncode, json.loads(out[out.find("{"):])


# what differs when only the content of a file changed
CONTENT = {"size", "sha512"}
# a directory whose size or link count changed only got entries added or removed -
# those entries are reported themselves
DIR_NOISE = {"size", "linkcount", "lcount", "nlink"}


def entries(report):
    details = report.get("details") or {}
    for change in ("added", "removed", "changed"):
        items = report.get(change) or {}
        if isinstance(items, list):          # tolerate a list of {"path": ...}
            items = {i["path"]: i.get("summary", "") for i in items}
        for path, summary in sorted(items.items()):
            summary = summary if isinstance(summary, str) else ""
            ftype = summary[:1] or "?"
            if change == "changed" and ftype == "d" and set(details.get(path, {})) <= DIR_NOISE:
                continue
            yield {"path": path, "change": change, "ftype": ftype, "summary": summary,
                   "attrs": sorted(details.get(path, {}))}


def owner(path):
    p = subprocess.run(["rpm", "-qf", "--qf", "%{NAME}\n", path], capture_output=True, text=True)
    return p.stdout.splitlines()[0] if p.returncode == 0 and p.stdout else ""


def verify(packages):
    """path -> (attributes, config file) for every file rpm -V reports as different"""
    bad = {}
    if not packages:
        return bad
    p = subprocess.run(["rpm", "-V", *sorted(packages)], capture_output=True, text=True)
    for line in p.stdout.splitlines():
        parts = line.split()
        if len(parts) < 2 or not parts[-1].startswith("/"):
            continue
        attrs = parts[0]
        if attrs != "missing" and set(attrs) <= set(".T"):     # only the mtime differs
            continue
        bad[parts[-1]] = (attrs, len(parts) == 3 and parts[1] == "c")
    return bad


def classify(items):
    for i in items:
        i["package"] = owner(i["path"])
    bad = verify({i["package"] for i in items if i["package"]})
    for i in items:
        if not i["package"]:
            i["verdict"] = "review"
        elif i["path"] in bad:
            i["verdict"] = "review" if bad[i["path"]][1] else "restore"
        else:
            i["verdict"] = "update"
    return items


def managed(items, paths, deployed):
    """Files Ansible manages. Only existing files: one that is new to AIDE is reviewed."""
    for i in items:
        if i["path"] not in paths or i["verdict"] != "review" or i["change"] == "added":
            continue
        if not deployed:
            i["verdict"] = "managed"
        # the tasks have run, so the content is right. Anything else that differs (type,
        # ACL, owner ...) is something they did not restore: a person looks at it
        elif i["change"] == "changed" and i["attrs"] and set(i["attrs"]) <= CONTENT:
            i["verdict"] = "update"
    return items


def digest(items):
    key = json.dumps([(i["path"], i["change"], i["summary"]) for i in items])
    return hashlib.sha256(key.encode()).hexdigest()


def remember(value):
    if value:
        with open(STATE, "w") as f:
            f.write(value + "\n")
    elif os.path.exists(STATE):
        os.remove(STATE)


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else ""
    rc, report = aide_check()
    items = classify(list(entries(report))[:MAX_ENTRIES])
    if mode in ("--managed", "--deployed"):
        managed(items, set(sys.argv[2:]), mode == "--deployed")
    if mode == "--remember":
        remember(digest(items) if items else "")
        return
    if mode != "--event":
        print(json.dumps({"rc": rc, "entries": items}))
        return
    if not items:
        remember("")
        return
    d = digest(items)
    last = open(STATE).read().strip() if os.path.exists(STATE) else ""
    if d == last:
        return
    count = lambda k, v: sum(1 for i in items if i[k] == v)
    event = {c: count("change", c) for c in ("added", "removed", "changed")}
    event.update({v: count("verdict", v) for v in ("restore", "update", "review")})
    event["paths"] = [i["path"] for i in items[:10]]
    syslog.openlog("aide-check", 0, syslog.LOG_AUTHPRIV)
    syslog.syslog(syslog.LOG_WARNING, json.dumps(event, separators=(",", ":")))
    remember(d)


if __name__ == "__main__":
    main()
