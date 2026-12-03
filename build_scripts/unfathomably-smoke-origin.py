#!/usr/bin/env python3
# Project: Unfathomably federation smoke tests
# File: unfathomably-smoke-origin.py
# Purpose: Validate advertised test origins separately from Docker addresses.
# Responsibilities: Canonical HTTP origins and explicit local IPv4 publication.
# This file does not change DNS, proxy configuration, TLS, or peer fetch policy.

import ipaddress
import re
import sys
from urllib.parse import urlsplit


def parse_origin(value):
    """Return safe endpoint fields for the generated Elixir configuration.

    Smoke actors use DNS names or IPv4 addresses. Reject other URI components
    rather than interpolating credentials or paths into an instance origin.
    """
    if not isinstance(value, str) or len(value) > 2048 or any(c.isspace() for c in value):
        raise ValueError("Smoke origin must be a bounded HTTP or HTTPS origin")
    uri = urlsplit(value)
    if (uri.scheme not in ("http", "https") or uri.username is not None
            or uri.password is not None or uri.path not in ("", "/")
            or uri.query or uri.fragment):
        raise ValueError("Smoke origin must not contain credentials, paths, queries or fragments")
    host = uri.hostname
    if (not host or len(host) > 253
            or not all(re.fullmatch(r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?", label)
                       for label in host.split("."))):
        raise ValueError("Smoke origin requires an ASCII DNS name or IPv4 address")
    default_port = 443 if uri.scheme == "https" else 80
    port = uri.port if uri.port is not None else default_port
    if not 1 <= port <= 65535:
        raise ValueError("Smoke origin port is outside the TCP port range")
    authority = host if port == default_port else host + ":" + str(port)
    return uri.scheme, host, port, uri.scheme + "://" + authority


def parse_bind_address(value):
    """An explicit LAN bind is required for a separately managed QA gateway."""
    address = ipaddress.IPv4Address(value)
    private_networks = ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16")
    if not (address.is_loopback or any(address in ipaddress.ip_network(network)
                                       for network in private_networks)):
        raise ValueError("Smoke publication requires a loopback or RFC1918 IPv4 address")
    return str(address)


def parse_public_https_origin(value):
    """Validate public DNS syntax without changing resolution or fetch policy.

    This is a configuration check, not proof that DNS or TLS currently works.
    The stock peer must still resolve and verify the real public endpoint.
    """
    fields = parse_origin(value)
    scheme, host, port, _origin = fields
    if scheme != "https" or port != 443:
        raise ValueError("Stock peer qualification requires HTTPS on port 443")
    try:
        ipaddress.ip_address(host)
    except ValueError:
        pass
    else:
        raise ValueError("Stock peer qualification requires an operator-owned public DNS name")
    reserved = ("localhost", "local", "test", "invalid", "example", "internal",
                "onion", "alt", "home.arpa", "example.com", "example.net", "example.org")
    if "." not in host or any(host == suffix or host.endswith("." + suffix)
                              for suffix in reserved):
        raise ValueError("Stock peer qualification requires an operator-owned public DNS name")
    return fields


def main(arguments):
    if len(arguments) == 2 and arguments[0] == "--bind":
        print(parse_bind_address(arguments[1]))
    elif len(arguments) == 2 and arguments[0] == "--public-https":
        print("\t".join(str(field) for field in parse_public_https_origin(arguments[1])))
    elif len(arguments) == 1:
        print("\t".join(str(field) for field in parse_origin(arguments[0])))
    else:
        raise ValueError("Expected an origin, --public-https origin, or --bind local IPv4 address")


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except ValueError as error:
        print(str(error), file=sys.stderr)
        raise SystemExit(1)

# end of unfathomably-smoke-origin.py
