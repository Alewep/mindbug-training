"""Generate immutable metadata from the actual signed APK, never from an unsigned build."""
import hashlib
import json
import re
import sys
from pathlib import Path
version, code, tag = sys.argv[1:]
assert re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version)
assert code.isdigit() and 0 < int(code) <= 2100000000
assert tag == f"v{version}-b{code}"
apk = Path("dist/Mindbug-Training.apk")
h = hashlib.sha256()
with apk.open("rb") as f:
    for block in iter(lambda: f.read(1024 * 1024), b""):
        h.update(block)
changelog = Path("CHANGELOG.md").read_text(encoding="utf-8")
notes = re.split(r"(?m)^## ", changelog, maxsplit=2)[1].strip()[:4000]
manifest = dict(schema=1, package="fr.alewep.mindbug_training", version=version,
                versionCode=int(code), tag=tag, apk=apk.name, size=apk.stat().st_size,
                sha256=h.hexdigest(), notes=notes)
Path("dist/update.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
