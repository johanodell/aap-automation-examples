#!/usr/bin/env python3
"""Talks to the HAProxy runtime API over TCP.

  haproxy_cli.py HOST PORT stat BACKEND
      -> JSON {"web01": {"status": "UP", "sessions": 0, "admin": "READY"}, ...}
  haproxy_cli.py HOST PORT state BACKEND SERVER ready|drain|maint
      -> sets the server's admin state, prints the new stat line as JSON

Run by the role windows_web_rolling_update on the controller, which must reach
the runtime API.
"""
import csv
import io
import json
import socket
import sys


def cmd(host, port, line):
    with socket.create_connection((host, int(port)), timeout=10) as s:
        s.sendall((line + "\n").encode())
        out = b""
        while True:
            data = s.recv(65536)
            if not data:
                break
            out += data
    return out.decode()


def stat(host, port, backend):
    text = cmd(host, port, "show stat").lstrip("# ")
    servers = {}
    for row in csv.DictReader(io.StringIO(text)):
        if row["pxname"] == backend and row["svname"] not in ("FRONTEND", "BACKEND"):
            servers[row["svname"]] = {
                "status": row["status"],            # UP, DOWN, DRAIN, MAINT, ...
                "sessions": int(row["scur"] or 0),  # open connections right now
            }
    return servers


def main(argv):
    host, port, action, backend = argv[1:5]
    if action == "stat":
        print(json.dumps(stat(host, port, backend)))
    elif action == "state":
        server, state = argv[5], argv[6]
        if state not in ("ready", "drain", "maint"):
            sys.exit("state must be ready, drain or maint")
        answer = cmd(host, port, f"set server {backend}/{server} state {state}").strip()
        if answer:
            sys.exit(f"HAProxy: {answer}")
        print(json.dumps(stat(host, port, backend).get(server, {})))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv)
