#!/usr/bin/python3
"""List the rules a profile of an SCAP datastream selects, filtered.

ssg_profile_rules.py <datastream> <profile suffix> <include regex> [skip rule ...]
Prints one short rule id per line (e.g. sshd_set_max_auth_tries).
Run on the managed host by the role cis_drift (remediate).
"""
import re
import sys
import xml.etree.ElementTree as ET

ds, profile, include, skip = sys.argv[1], sys.argv[2], re.compile(sys.argv[3]), set(sys.argv[4:])
NS = "{http://checklists.nist.gov/xccdf/1.2}"
PREFIX = "xccdf_org.ssgproject.content_rule_"

for _, el in ET.iterparse(ds):
    if el.tag == NS + "Profile" and el.get("id", "").endswith("content_profile_" + profile):
        rules = [s.get("idref").replace(PREFIX, "") for s in el.findall(NS + "select")
                 if s.get("selected") == "true"]
        for r in rules:
            if include.search(r) and r not in skip:
                print(r)
        sys.exit(0)
sys.exit("profile %s not found in %s" % (profile, ds))
