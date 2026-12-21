#!/usr/bin/env python3
"""Exit 0 only if backend/migrations matches the live ledger in LEDGER.md5:
every listed file exists with exactly that md5, and every .sql file is either
listed, a declared drift file (DRIFT.txt), or newer than the newest listed version (a pending migration)."""
import hashlib, sys
from pathlib import Path
d = Path(__file__).resolve().parents[2] / "backend" / "migrations"
want = {}
for line in (d / "LEDGER.md5").read_text().splitlines():
    if line.strip() and not line.startswith("#"):
        f, h = line.split(); want[f] = h
bad = []
for f, h in want.items():
    p = d / f
    if not p.exists(): bad.append(f"missing {f}"); continue
    got = hashlib.md5(p.read_bytes()).hexdigest()
    if got != h: bad.append(f"md5 mismatch {f}: {got} != {h}")
drift = set()
if (d / "DRIFT.txt").exists():
    for line in (d / "DRIFT.txt").read_text().splitlines():
        if line.strip() and not line.startswith("#"):
            drift.add(line.strip())
for f in sorted(drift):
    p = d / f
    if not p.exists(): bad.append(f"DRIFT.txt lists missing {f}")
    elif "_drift_" not in f or not p.read_text().startswith("-- DRIFT (repo only"):
        bad.append(f"drift file must be named *_drift_* and start with '-- DRIFT (repo only': {f}")
newest = max(f.split("_")[0] for f in want)
for p in sorted(d.glob("*.sql")):
    if p.name not in want and p.name not in drift and p.name.split("_")[0] <= newest:
        bad.append(f"not in live ledger (and not newer than it): {p.name}")
print("\n".join(bad) if bad else f"{len(want)} migrations match the live ledger")
sys.exit(1 if bad else 0)
