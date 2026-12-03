#!/usr/bin/env python3
"""Unfathomably: unfathomably-nodebb-private-tls.py.

Prepare a trusted HTTPS edge for the isolated NodeBB stock-peer fixture.
Own certificate generation, reserved test origins and proxy configuration.
Do not start containers, contact peers or change ActivityPub validation.
"""

import argparse
import json
import os
from pathlib import Path
import re
import shlex
import subprocess
from urllib.parse import urlsplit


def origin(value):
    parsed = urlsplit(value)
    host = parsed.hostname or ""
    if (parsed.scheme != "https" or parsed.port not in (None, 443)
            or parsed.username is not None or parsed.password is not None
            or parsed.path not in ("", "/") or parsed.query or parsed.fragment
            or len(host) > 253 or not host.endswith(".test")
            or any(not re.fullmatch(r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?", part)
                   for part in host.split("."))):
        raise ValueError("Private TLS origins must be HTTPS reserved .test hosts")
    return "https://" + host, host


def container_name(value):
    if not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9_.-]{0,127}", value):
        raise ValueError("Unsafe private fixture container name")
    return value


def prepare(args):
    a, a_host = origin(args.a_origin)
    b, b_host = origin(args.b_origin)
    peer, peer_host = origin(args.peer_origin)
    if len({a_host, b_host, peer_host}) != 3:
        raise ValueError("Private TLS actors require distinct origins")
    if {a_host, peer_host} & {args.raw_a_host, args.raw_peer_host}:
        raise ValueError("TLS edge aliases must differ from raw HTTP aliases")
    backend = container_name(args.backend)
    peer_container = container_name(args.peer)
    work = Path(args.work_dir).resolve(strict=True)
    tls = work / "tls"
    tls.mkdir(mode=0o700)

    def run(*command):
        subprocess.run(command, cwd=tls, check=True, capture_output=True, timeout=30)

    run("openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-sha256",
        "-days", "2", "-keyout", "ca.key", "-out", "ca.crt", "-subj",
        "/CN=Unfathomably disposable NodeBB QA CA", "-addext",
        "basicConstraints=critical,CA:TRUE", "-addext",
        "keyUsage=critical,keyCertSign,cRLSign")
    run("openssl", "req", "-new", "-newkey", "rsa:2048", "-nodes", "-sha256",
        "-keyout", "edge.key", "-out", "edge.csr", "-subj", "/CN=" + peer_host)
    (tls / "edge.ext").write_text(
        "basicConstraints=critical,CA:FALSE\n"
        "keyUsage=critical,digitalSignature,keyEncipherment\n"
        "extendedKeyUsage=serverAuth\nsubjectAltName="
        + ",".join("DNS:" + host for host in (a_host, b_host, peer_host)) + "\n")
    run("openssl", "x509", "-req", "-in", "edge.csr", "-CA", "ca.crt",
        "-CAkey", "ca.key", "-CAcreateserial", "-out", "edge.crt", "-days", "2",
        "-sha256", "-extfile", "edge.ext")
    for name in ("ca.key", "edge.key"):
        (tls / name).chmod(0o600)
    # Node adds this CA to its ordinary roots; SSL_CERT_FILE replaces roots,
    # so the backend receives a combined bundle rather than losing public CAs.
    system_ca = Path("/etc/ssl/certs/ca-certificates.crt")
    (tls / "ca-bundle.pem").write_bytes(system_ca.read_bytes() + b"\n" + (tls / "ca.crt").read_bytes())
    for host in (a_host, peer_host):
        run("openssl", "verify", "-CAfile", "ca.crt", "-verify_hostname", host, "edge.crt")

    certificate = """
    ssl_certificate /opt/smoke-tls/edge.crt;
    ssl_certificate_key /opt/smoke-tls/edge.key;
    ssl_protocols TLSv1.2 TLSv1.3;
"""

    def proxy(upstream, host):
        return f"""
    client_max_body_size 20m;
    location / {{
      proxy_pass http://{upstream};
      proxy_http_version 1.1;
      proxy_set_header Host {host};
      proxy_set_header X-Forwarded-Host {host};
      proxy_set_header X-Forwarded-Proto https;
      proxy_set_header X-Forwarded-For $remote_addr;
      proxy_set_header Upgrade $http_upgrade;
      proxy_set_header Connection $connection_upgrade;
    }}
"""

    config = "events {}\nhttp {\n  map $http_upgrade $connection_upgrade { default upgrade; '' close; }\n"
    config += "  server { listen 80;\n" + proxy(peer_container + ":4567", peer_host) + "  }\n"
    config += "  server { listen 443 ssl default_server; server_name _;\n" + certificate + "    return 421;\n  }\n"
    for host, upstream in ((peer_host, peer_container + ":4567"), (a_host, backend + ":4000")):
        config += f"  server {{ listen 443 ssl; server_name {host};\n" + certificate + proxy(upstream, host) + "  }\n"
    config += "}\n"
    (work / "nodebb-private-tls.conf").write_text(config)
    values = {
        "SMOKE_A_ORIGIN": a, "SMOKE_B_ORIGIN": b,
        "SMOKE_EXTRA_CA_CERT": str(tls / "ca-bundle.pem"),
        "SMOKE_TEST_PRIVATE_FEDERATION_PEER_ORIGINS": ",".join((a, b, peer)),
        "NODEBB_AP_BASE": peer, "NODEBB_HOST": peer_host,
        "NODEBB_PRIVATE_A_TLS_HOST": a_host, "NODEBB_FORWARD_SCHEME": "https",
        "NODEBB_PRIVATE_ALLOWED_HOSTS": ",".join((a_host, b_host, peer_host)),
    }
    env = work / "nodebb-private-tls.env"
    env.write_text("\n".join(key + "=" + shlex.quote(value) for key, value in values.items()) + "\n")
    env.chmod(0o600)
    print(json.dumps({"private_tls_prepared": True, "origins": [a, peer],
                      "pair_b_started": False, "verification_disabled": False}))


def configure(args):
    path = Path(args.config)
    config = json.loads(path.read_text())
    if not isinstance(config, dict):
        raise ValueError("NodeBB configuration must be an object")
    # The app port is private to this owned Docker network; the sole published
    # proxy overwrites forwarded headers. Preserve scheme for RFC 9421 checks.
    config["trust_proxy"] = True
    path.write_text(json.dumps(config, indent=2) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    command = commands.add_parser("prepare")
    for name in ("work-dir", "backend", "peer", "raw-a-host", "raw-peer-host"):
        command.add_argument("--" + name, required=True)
    command.add_argument("--a-origin", default="https://smoke-a.test")
    command.add_argument("--b-origin", default="https://smoke-b.test")
    command.add_argument("--peer-origin", default="https://nodebb-smoke.test")
    command.set_defaults(action=prepare)
    command = commands.add_parser("configure")
    command.add_argument("--config", required=True)
    command.set_defaults(action=configure)
    args = parser.parse_args()
    args.action(args)


if __name__ == "__main__":
    main()

# end of unfathomably-nodebb-private-tls.py
