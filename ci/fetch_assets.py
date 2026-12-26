#!/usr/bin/env python3
"""Make sure every official illustration and wordlist MP3 is present and matches the manifest.

If a file is already in Irodori/Resources and its SHA256 matches, it is kept.
Otherwise it is downloaded from irodori.jpf.go.jp and checked again.
"""
import hashlib
import sys
import time
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RES = ROOT / "Irodori" / "Resources"
MANIFEST = ROOT / "ci" / "assets_manifest.tsv"

def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()

def valid_magic(path: Path) -> bool:
    head = path.read_bytes()[:8]
    if path.suffix.lower() == ".png":
        return head == b"\x89PNG\r\n\x1a\n"
    if path.suffix.lower() == ".mp3":
        return head[:3] == b"ID3" or (len(head) >= 2 and head[0] == 0xFF and (head[1] & 0xE0) == 0xE0)
    return False

def download(url: str, dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    last = None
    for attempt in range(4):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
            with urllib.request.urlopen(req, timeout=60) as r:
                data = r.read()
            dest.write_bytes(data)
            return
        except Exception as e:  # noqa: BLE001
            last = e
            time.sleep(2 * (attempt + 1))
    raise RuntimeError(f"download failed {url}: {last}")

def main() -> int:
    rows = [line.rstrip("\n").split("\t") for line in MANIFEST.read_text(encoding="utf-8").splitlines() if line.strip()]
    downloaded = 0
    bad = []
    for rel, digest, size, url in rows:
        dest = RES / rel
        if dest.exists() and sha256(dest) == digest and valid_magic(dest):
            continue
        download(url, dest)
        downloaded += 1
        if sha256(dest) != digest or not valid_magic(dest) or dest.stat().st_size != int(size):
            bad.append(rel)
    png = len(list((RES / "illust").rglob("*.png")))
    mp3 = len(list((RES / "audio").rglob("*.mp3")))
    print(f"manifest rows={len(rows)} downloaded={downloaded} png={png} mp3={mp3} bad={len(bad)}")
    for rel in bad[:20]:
        print("BAD", rel)
    if bad or png != 707 or mp3 != 223 or len(rows) != 930:
        return 1
    return 0

if __name__ == "__main__":
    sys.exit(main())
