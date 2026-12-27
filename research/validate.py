"""Check migration invariants, archived model provenance and registry consistency."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
def read(path):
    return (ROOT / path).read_text(encoding="utf-8")
def load(path):
    return json.loads(read(path))
def digest(path):
    return hashlib.sha256((ROOT / path).read_bytes()).hexdigest()

def validate(require_archive=False):
    r = load("research/registry.json")
    assert r["schema"] == 1
    exps = {e["id"]:e for e in r["experiments"]}
    assert len(exps) == len(r["experiments"])
    algorithms = {a["id"]:a for a in r["algorithms"]}
    assert len(algorithms) == len(r["algorithms"])
    for a in algorithms.values():
        assert (ROOT/a["path"]).is_file(), a["path"]
    manifest = load("assets/models/manifest.json")
    runtime = {m["id"]:m for m in manifest["models"]}
    seen = set()
    shipped = set()
    for g in r["generations"]:
        exp = exps[g["experiment"]]
        assert g["search"] in algorithms
        cfg = load(g["folder"]+"/config.json")
        assert all(cfg[k] == v for k,v in g.items())
        assert cfg["source_run"] == exp["run"] and cfg["artifact"] == exp["artifact"]
        assert cfg["training"]["games"] == exp["games"] == 100000
        for w in g["weights"]:
            assert w["id"] not in seen
            seen.add(w["id"])
            if "runtime_id" in w:
                m = runtime[w["runtime_id"]]
                shipped.add(w["runtime_id"])
                assert m["canonical_id"] == w["id"] and m["architecture"] == w["architecture"]
                assert m["training_family"] == g["family"] and m["generation"] == g["generation"]
                assert m["training_search"] == g["search"] and m["training_depth"] == g["depth"]
                assert m["training_quiescence"] == g["quiescence"] and m["source_run"] == exp["run"]
            path = ROOT / w["path"]
            if not path.exists():
                assert not require_archive and g["status"] == "experimental", w["path"]
                continue
            model = json.loads(path.read_text(encoding="utf-8"))
            assert model["architecture"] == w["architecture"]
            for key in ["rules_version","data_revision","rotation_id","rotation_revision"]:
                scope_key = "rotation" if key == "rotation_id" else key
                assert model[key] == r["scope"][scope_key], (w["id"],key)
            if "sha256" in w:
                assert digest(w["path"]) == w["sha256"]
    assert shipped == set(runtime)
    for e in exps.values():
        for path in e.get("sources_current",[]):
            assert (ROOT/path).is_file(), path
        if e["status"] != "completed" or not e.get("artifact"):
            continue
        p = ROOT/e["folder"]/"provenance.json"
        if not p.exists():
            assert not require_archive, e["id"]
            continue
        prov = json.loads(p.read_text())
        assert prov["experiment"] == e["id"] and prov["run"] == e["run"] and prov["artifact"] == e["artifact"]
        assert prov["files"]
        for path,sha in prov["files"].items():
            assert digest(path) == sha, path
    print("Registry, runtime IDs, model compatibility and available archive hashes verified.")

def validate_refactor():
    # One-time byte-for-byte proof of the initial migration; do not run on future algorithm revisions.
    r = load("research/registry.json")
    base = r["baseline_commit"]
    source = subprocess.check_output(["git","show",base+":lib/ai/search.dart"],cwd=ROOT,text=True)
    markers = ["enum AiMode","double evaluate(","class _Timeout","/// Resolve the current action",
               "class _Entry","class _Minimax","class _Arm","typedef PositionScore",
               "/// Independent deterministic worlds","/// Complete root evaluations","void _analysisWorker","SearchResult search("]
    index = [source.index(m) for m in markers]
    def chunk(a,b=None):
        return source[index[a]:index[b] if b is not None else len(source)]
    parts = {
        "search/search_types.dart":chunk(0,1)+chunk(2,3)+chunk(4,5),
        "evaluation/heuristic.dart":chunk(1,2)+chunk(7,8),
        "search/quiescence.dart":chunk(3,4),
        "search/minimax.dart":chunk(5,6),
        "search/ismcts_rollout.dart":chunk(6,7),
        "search/sampled_minimax.dart":chunk(8,9),
        "search/analysis.dart":chunk(9,11),
        "search/dispatch.dart":chunk(11),
    }
    for path, expected in parts.items():
        assert read("lib/ai/"+path) == "part of '../search.dart';\n\n"+expected, path
    for old,new,replacements in [
        ("lib/ai/neural_features.dart","lib/ai/evaluation/neural_features.dart",[("'../engine/game_engine.dart'","'../../engine/game_engine.dart'")]),
        ("lib/ai/neural_model.dart","lib/ai/evaluation/neural_model.dart",[("'../engine/game_engine.dart'","'../../engine/game_engine.dart'")]),
        ("lib/ai/model_store.dart","lib/ai/registry/model_store.dart",[("'../data/game_data.dart'","'../../data/game_data.dart'"),("'neural_model.dart'","'../evaluation/neural_model.dart'")]),
    ]:
        original = subprocess.check_output(["git","show",base+":"+old],cwd=ROOT,text=True)
        for a,b in replacements: original=original.replace(a,b)
        assert original == read(new), new
    print("Existing search, evaluation and runtime model-store bodies unchanged; only paths/imports moved.")

if __name__ == "__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--require-archive",action="store_true")
    parser.add_argument("--verify-migration",action="store_true")
    args=parser.parse_args()
    validate(args.require_archive)
    if args.verify_migration: validate_refactor()
