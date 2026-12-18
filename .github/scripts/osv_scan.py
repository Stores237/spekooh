#!/usr/bin/env python3
"""Check every pinned dependency against the OSV vulnerability database.

Covers the backend (backend/requirements.txt, PyPI) and the app
(app/pubspec.lock, pub). OSV includes GitHub's own advisories, so this
finds what Dependabot alerts on, without needing a GitHub token.

Exits 1 when anything is vulnerable and prints, per package, the advisory
IDs, their severities, and the lowest version that fixes all of them: the
version to bump to. Standard library only, so CI needs no install step.

    python3 .github/scripts/osv_scan.py            # from the repo root
    python3 .github/scripts/osv_scan.py --json out.json

Only package names and versions are sent to api.osv.dev. See SECURITY.md,
"Dependency vulnerabilities: what to do when the scan fails".
"""

import argparse
import concurrent.futures
import json
import re
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OSV = "https://api.osv.dev/v1"


def _post(url: str, payload: dict) -> dict:
    req = urllib.request.Request(url, data=json.dumps(payload).encode(), headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=60) as resp:
        return json.load(resp)


def _get(url: str) -> dict:
    with urllib.request.urlopen(url, timeout=60) as resp:
        return json.load(resp)


def pinned_packages() -> list[tuple[str, str, str]]:
    pkgs = []
    for line in (ROOT / "backend" / "requirements.txt").read_text().splitlines():
        line = line.split("#")[0].strip()
        m = re.match(r"([A-Za-z0-9_.\-]+)(?:\[[^\]]*\])?==([^\s;]+)", line)
        if m:
            pkgs.append(("PyPI", m.group(1), m.group(2)))
    lock = (ROOT / "app" / "pubspec.lock").read_text()
    for m in re.finditer(r'(?m)^  ([a-z0-9_]+):\n(?:    .*\n)*?    source: hosted\n    version: "([^"]+)"', lock):
        pkgs.append(("Pub", m.group(1), m.group(2)))
    return pkgs


def _version_key(v: str) -> tuple:
    """Good enough ordering for PyPI and pub release versions (numbers
    compared numerically; a pre-release tag sorts before its release)."""
    main, _, pre = re.split(r"[+]", v)[0].partition("-")
    nums = [int(x) for x in re.findall(r"\d+", main)][:6]
    nums += [0] * (6 - len(nums))  # 1.2 == 1.2.0, and every key compares
    return tuple(nums) + ((0, pre) if pre else (1, ""),)


def lowest_fix(name: str, current: str, vulns: list[dict]) -> str | None:
    """The lowest version that is past every advisory affecting `current`."""
    cur = _version_key(current)
    needed = None
    for vuln in vulns:
        fixes = []
        for affected in vuln.get("affected", []):
            if affected.get("package", {}).get("name", "").lower() != name.lower():
                continue
            for rng in affected.get("ranges", []):
                introduced = None
                for event in rng.get("events", []):
                    if "introduced" in event:
                        introduced = event["introduced"]
                    if "fixed" in event:
                        applies = introduced in (None, "0") or _version_key(introduced) <= cur
                        if applies and _version_key(event["fixed"]) > cur:
                            fixes.append(event["fixed"])
        if not fixes:
            return None  # at least one advisory has no fix yet: say so
        best = min(fixes, key=_version_key)
        if needed is None or _version_key(best) > _version_key(needed):
            needed = best
    return needed


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--json", help="also write the findings to this file")
    args = parser.parse_args()

    pkgs = pinned_packages()
    queries = [{"package": {"ecosystem": e, "name": n}, "version": v} for e, n, v in pkgs]
    results = _post(f"{OSV}/querybatch", {"queries": queries})["results"]
    vulnerable = [(pkg, [v["id"] for v in r["vulns"]]) for pkg, r in zip(pkgs, results) if r.get("vulns")]

    print(f"Scanned {len(pkgs)} pinned packages against OSV.")
    findings = []
    for (eco, name, version), ids in vulnerable:
        with concurrent.futures.ThreadPoolExecutor(8) as pool:
            vulns = list(pool.map(lambda i: _get(f"{OSV}/vulns/{i}"), ids))
        severities: dict[str, int] = {}
        for v in vulns:
            s = (v.get("database_specific") or {}).get("severity") or "UNRATED"
            severities[s] = severities.get(s, 0) + 1
        fix = lowest_fix(name, version, vulns)
        findings.append({"ecosystem": eco, "package": name, "version": version, "fix": fix, "severities": severities, "advisories": ids})
        sev = ", ".join(f"{n} {s.lower()}" for s, n in sorted(severities.items()))
        print(f"  {eco:4} {name} {version}: {len(ids)} advisories ({sev}) -> bump to {fix or 'NO FIX YET'}")
        print(f"       {' '.join(ids)}")

    if args.json:
        Path(args.json).write_text(json.dumps(findings, indent=2))
    if findings:
        print(f"\n{len(findings)} vulnerable package(s). Follow SECURITY.md: 'Dependency vulnerabilities'.")
        return 1
    print("No known vulnerabilities.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
