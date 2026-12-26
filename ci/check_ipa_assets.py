#!/usr/bin/env python3
"""Check that every manifest file is inside Payload/Irodori.app with the expected SHA256."""
import hashlib
import sys
from pathlib import Path

app = Path("Payload/Irodori.app")
rows = [l.rstrip("\n").split("\t") for l in Path("ci/assets_manifest.tsv").read_text().splitlines() if l.strip()]
bad = []
for rel, digest, size, url in rows:
    p = app / rel
    if not p.exists() or hashlib.sha256(p.read_bytes()).hexdigest() != digest:
        bad.append(rel)
print("manifest checked", len(rows), "mismatches", len(bad))
if bad:
    print("\n".join(bad[:20]))
    sys.exit(1)
