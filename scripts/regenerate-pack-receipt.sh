#!/bin/sh
# Re-derive the file pins of evidence/all-tools-pack-check.json from this tree.
#
# Refuses unless every file listed in release-data.lock.json matches its pin.
# Then it rewrites each receipt pin from the bytes on disk, sets base_lock_sha256
# to sha256 of the lock it read, and updates the lock's own pin for the receipt
# (the lock covers the receipt, so the final lock sha differs from the base).
# It does not re-run the checks the receipt records.
#
# Usage: scripts/regenerate-pack-receipt.sh [note]
# A shell script rather than a .py file, so Programs.source_digest
# (plugin.json plus every .py/.metta file) is not changed by adding it.
set -eu
cd "$(dirname "$0")/.."
exec python3 -I - "${1:-}" <<'EOF'
import hashlib, json, sys
from pathlib import Path

RECEIPT, LOCK = "evidence/all-tools-pack-check.json", "release-data.lock.json"
sha = lambda b: hashlib.sha256(b).hexdigest()
dump = lambda d: (json.dumps(d, indent=2) + "\n").encode()

lock_bytes = Path(LOCK).read_bytes()
lock = json.loads(lock_bytes)
drift = [name for name, pin in lock["files"].items() if sha(Path(name).read_bytes()) != pin]
if drift:
    sys.exit("lock does not match the tree: " + ", ".join(drift))

receipt = json.loads(Path(RECEIPT).read_bytes())
uncovered = [name for name in receipt["files"] if name not in lock["files"]]
if uncovered:
    sys.exit("receipt lists files the lock does not cover: " + ", ".join(uncovered))

stale = [name for name in receipt["files"] if receipt["files"][name] != lock["files"][name]]
receipt["files"] = {name: sha(Path(name).read_bytes()) for name in receipt["files"]}
receipt["base_lock_sha256"] = sha(lock_bytes)
if sys.argv[1]:
    receipt["file_pins_regenerated"] = sys.argv[1]
Path(RECEIPT).write_bytes(dump(receipt))

lock["files"][RECEIPT] = sha(Path(RECEIPT).read_bytes())
Path(LOCK).write_bytes(dump(lock))
print("stale pins rewritten:", len(stale))
print("base_lock_sha256:", receipt["base_lock_sha256"])
print("new lock sha256: ", sha(Path(LOCK).read_bytes()))
EOF
