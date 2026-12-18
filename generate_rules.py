#!/usr/bin/env python3
"""Generate deterministic rules. No network calls, no dependencies."""
import json
from pathlib import Path
import re

root = Path(__file__).resolve().parent
domains = sorted({line.strip() for line in (root / "trackers.txt").read_text().splitlines()
                  if line.strip() and not line.lstrip().startswith("#")})
rules = [{"trigger": {"url-filter": ".*", "load-type": ["third-party"]},
          "action": {"type": "block-cookies"}}]
# Only third-party requests: avoid blocking direct visits to the listed services.
for domain in domains:
    assert re.fullmatch(r"[a-z0-9-]+(?:\.[a-z0-9-]+)+", domain), domain
    # Bounded authority match with optional subdomains and port.
    pattern = r"^https?://([a-z0-9.-]+\.)?" + domain.replace(".", r"\.") + r"[:/]"
    rules.append({"trigger": {"url-filter": pattern, "load-type": ["third-party"]},
                  "action": {"type": "block"}})
# Block common cross-site Facebook and TikTok tracking endpoints.
for pattern in [r"^https?://([a-z0-9.-]+\.)?facebook\.com/tr[/?]",
                r"^https?://([a-z0-9.-]+\.)?tiktok\.com/api/v[0-9]+/pixel/"]:
    rules.append({"trigger": {"url-filter": pattern, "load-type": ["third-party"]},
                  "action": {"type": "block"}})

# An optional stronger mode. It is separate, so it can be enabled without recompiling.
lockdown = [{"trigger": {"url-filter": "^https?://", "load-type": ["third-party"]},
             "action": {"type": "block"}}]
for name, data in [("privacy-rules", rules), ("lockdown-rules", lockdown)]:
    (root / "Resources" / (name + ".json")).write_text(json.dumps(data, indent=2) + "\n")
print(f"Generated {len(domains)} tracker domains + endpoint and cookie rules.")
