"""Generate an iOS .mobileconfig that points the iPhone at a DoH server (the Phase 1 test harness)."""
from __future__ import annotations

import plistlib
import uuid
from urllib.parse import urlparse

NS = uuid.UUID("5d1a6f1e-7b52-4a47-9d6c-1a0e5f2c9a10")  # fixed namespace -> reproducible UUIDs


def build(doh_url: str, name: str = "Tracelight test DNS", identifier: str = "app.tracelight.poc.dns") -> bytes:
    u = urlparse(doh_url)
    if u.scheme != "https" or not u.netloc:
        raise ValueError("DoH URL must be https://host/path")
    payload = {
        "PayloadType": "com.apple.dnsSettings.managed",
        "PayloadIdentifier": f"{identifier}.settings",
        "PayloadUUID": str(uuid.uuid5(NS, "payload:" + doh_url)).upper(),
        "PayloadVersion": 1,
        "PayloadDisplayName": name,
        "DNSSettings": {"DNSProtocol": "HTTPS", "ServerURL": doh_url},
    }
    profile = {
        "PayloadType": "Configuration",
        "PayloadIdentifier": identifier,
        "PayloadUUID": str(uuid.uuid5(NS, "profile:" + doh_url)).upper(),
        "PayloadVersion": 1,
        "PayloadDisplayName": name,
        "PayloadDescription": "Sends this phone's DNS lookups to a self-hosted Tracelight test resolver. Remove it when the test ends.",
        "PayloadContent": [payload],
    }
    return plistlib.dumps(profile, fmt=plistlib.FMT_XML)
