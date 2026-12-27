"""Import pinned JSON artifacts into the research archive; no downloaded code runs."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
REGISTRY = ROOT / "research/registry.json"

def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def gh(*args):
    return subprocess.check_output(["gh", *map(str, args)], text=True)

def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

def archive(repo, only=None):
    registry = json.loads(REGISTRY.read_text())
    for exp in registry["experiments"]:
        if only and exp["id"] not in only:
            continue
        if exp["status"] != "completed" or not exp.get("artifact"):
            continue
        expected = exp["artifact"]
        meta = json.loads(gh("api", f"repos/{repo}/actions/artifacts/{expected['id']}"))
        assert meta["id"] == expected["id"] and meta["name"] == expected["name"]
        assert meta["workflow_run"]["id"] == exp["run"] and not meta["expired"], exp["id"]
        dest = ROOT / exp["folder"]
        dest.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory() as tmp:
            subprocess.run(["gh", "run", "download", str(exp["run"]), "--repo", repo,
                            "--name", expected["name"], "--dir", tmp], check=True)
            files = sorted(Path(tmp).rglob("*.json"))
            assert files, f"No JSON reports: {exp['id']}"
            seen = set()
            provenance = {"experiment": exp["id"], "run": exp["run"], "artifact": expected,
                          "source_commit": meta["workflow_run"].get("head_sha"), "files": {}}
            for path in files:
                assert path.name not in seen, f"Duplicate artifact basename: {path.name}"
                seen.add(path.name)
                assert path.stat().st_size <= 25_000_000, f"Large JSON needs explicit archive policy: {path.name}"
                json.loads(path.read_text(encoding="utf-8"))
                # Shipped G1/G2 weights are already durable in assets; never duplicate or overwrite them.
                if exp["id"] == "EXP-001" and path.name in ("eval_small.json", "eval_deep.json"):
                    target = ROOT / "assets/models" / path.name
                    assert sha256(path) == sha256(target), f"Historical G1 weights differ: {path.name}"
                else:
                    target = dest / path.name
                    if target.exists():
                        assert sha256(path) == sha256(target), f"Immutable archived file changed: {target}"
                    else:
                        shutil.copyfile(path, target)
                provenance["files"][target.relative_to(ROOT).as_posix()] = sha256(target)
            if exp["id"] == "EXP-007":
                g = next(g for g in registry["generations"] if g["experiment"] == exp["id"])
                for model in g["weights"]:
                    path = ROOT / model["path"]
                    assert path.is_file() and sha256(path) == model["sha256"]
                assert {"metrics.json", "dataset.json"} <= seen
            write_json(dest / "provenance.json", provenance)
            print("ARCHIVED", exp["id"], len(provenance["files"]), flush=True)

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", default=os.environ.get("GITHUB_REPOSITORY", "Alewep/mindbug-training"))
    parser.add_argument("--only", nargs="+")
    args = parser.parse_args()
    archive(args.repo, args.only)
