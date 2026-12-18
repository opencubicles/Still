#!/usr/bin/env python3
"""Offline fixture tests of JSON structure and the subset of regex used.
Does not replace the native WebKit compiler or browser/network testing."""
import json
from pathlib import Path
import plistlib
import re

here = Path(__file__).resolve().parent
rules = json.loads((here / "Resources/privacy-rules.json").read_text())
lockdown = json.loads((here / "Resources/lockdown-rules.json").read_text())
assert rules[0] == {"trigger": {"url-filter": ".*", "load-type": ["third-party"]},
                    "action": {"type": "block-cookies"}}
domains = [x for x in (here / "trackers.txt").read_text().splitlines() if x and not x.startswith("#")]
assert len(set(domains)) == 109
assert len(rules) == len(domains) + 3
for r in rules + lockdown:
    assert r["trigger"]["load-type"] == ["third-party"]
    assert r["action"]["type"] in ("block-cookies", "block")
    re.compile(r["trigger"]["url-filter"])
for domain in domains:
    matches = [r for r in rules if r["action"]["type"] == "block" and
               re.search(r["trigger"]["url-filter"], "https://sub." + domain + "/v1")]
    assert matches, domain
def blocked(url, third_party=True):
    return third_party and any(r["action"]["type"] == "block" and
                               re.search(r["trigger"]["url-filter"], url)
                               for r in rules)
assert blocked("https://www.google-analytics.com/collect")
assert blocked("https://www.facebook.com/tr?id=5")
assert blocked("https://api.mixpanel.com:443/events")
assert not blocked("https://www.google-analytics.com/collect", False)
assert not blocked("https://google-analytics.com.evil.example/a")
assert not blocked("https://example.org/google-analytics.com/collect")
assert not blocked("https://example.org/")
assert len(lockdown) == 1
assert lockdown[0]["action"]["type"] == "block"
assert re.match(lockdown[0]["trigger"]["url-filter"], "https://example.org/")
for name in ["Info.plist", "Still.entitlements"]:
    plist = plistlib.loads((here / name).read_bytes())
    assert plist
print("PASS: rules structure, 109 tracker fixtures, hostname boundaries, party flags, plists.")
