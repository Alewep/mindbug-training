"""Validate fixed data and construct the generation/tournament job matrices."""
import json, os, subprocess, sys
from generation import generation
from pathlib import Path
base=Path("lab")
p=json.loads((base/"protocol.json").read_text())

d=p["data"];e=p["evaluation"]
assert p["version"]=="lab-v2"
assert d["games"]==d["shards"]*d["games_per_shard"]
assert e["pairs_per_match"]%e["pairs_per_shard"]==0
for path,sha in d["blobs"].items():
    assert subprocess.check_output(["git","hash-object",path],text=True).strip()==sha, f"Data drift: {path}"
g=generation(sys.argv[1])
assert g["protocol"]==p["version"] and g["parent"] is not None
assert g["backend"] in ("erpv","mlp")
assert p["generation"]["millis"] is None and all(m["millis"] is None for m in e["modes"].values())
assert g["depth"]==p["generation"]["depth"]
teacher=json.loads((base/"generations"/"champions"/g["family"]/f'g{g["generation"]-1}.json').read_text())
assert teacher["family"]==g["family"] and teacher["generation"]==g["generation"]-1
assert teacher["selection"]["complete"] and teacher["selection"]["millis"] is None
assert g["teacher"]==teacher
if "blob" in teacher:
    assert subprocess.check_output(["git","hash-object",teacher["weights"]],text=True).strip()==teacher["blob"]
n=len(g["required_matches"])*len(e["modes"])*(e["pairs_per_match"]//e["pairs_per_shard"])
with open(os.environ["GITHUB_OUTPUT"],"a") as out:
    print("shards="+json.dumps(list(range(d["shards"]))),file=out)
    print("matches="+json.dumps(list(range(n))),file=out)
