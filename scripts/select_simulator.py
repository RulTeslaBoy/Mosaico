"""Emit a GitHub Actions output for the newest available iOS 26 device."""
import json
import re
import subprocess
import sys

def choose(devices, family="iPhone"):
    candidates = []
    for runtime, entries in devices.items():
        match = re.search(r"\.iOS-(26(?:-\d+)+)$", runtime)
        if not match:
            continue
        version = tuple(map(int, match.group(1).split("-")))
        for entry in entries:
            if entry.get("isAvailable") and entry["name"].startswith(family):
                candidates.append((version, "Pro" in entry["name"], entry["name"], entry["udid"]))
    if not candidates:
        raise RuntimeError(f"No hay simulador {family} iOS 26 disponible")
    return max(candidates)[-1]

if __name__ == "__main__":
    payload = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"]))
    print(f"id={choose(payload['devices'])}")
