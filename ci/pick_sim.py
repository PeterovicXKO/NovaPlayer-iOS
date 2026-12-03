#!/usr/bin/env python3
"""Sucht einen verfügbaren iPhone-Simulator aus (neueste iOS-Version) und gibt seine Kennung aus."""
import json
import subprocess
import sys

data = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"]))
best = None
for runtime, devices in data["devices"].items():
    if "iOS" not in runtime:
        continue
    version = tuple(int(x) for x in runtime.split("iOS-")[-1].split("-") if x.isdigit())
    for d in devices:
        name = d["name"]
        if not name.startswith("iPhone") or not d.get("isAvailable", True):
            continue
        plain = not any(w in name for w in ("Pro", "Plus", "SE", "mini", "e"))  # normales Modell bevorzugen
        score = (version, plain, name)
        if best is None or score > best[0]:
            best = (score, d["udid"], name, runtime)
if best is None:
    sys.exit("kein iPhone-Simulator gefunden")
sys.stderr.write("Simulator: %s (%s)\n" % (best[2], best[3]))
print(best[1])
