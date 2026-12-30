"""Validate fixed data and construct the generation/tournament job matrices."""
import json, os, subprocess
from pathlib import Path
base=Path("tool/lab/generations")
p=json.loads((base/"protocol.json").read_text())
registry=json.loads((base/"registry.json").read_text())
d=p["data"];e=p["evaluation"]
assert p["version"]=="lab-v1"
assert d["games"]==d["shards"]*d["games_per_shard"]
assert e["pairs_per_match"]%e["pairs_per_shard"]==0
for path,sha in d["blobs"].items():
    assert subprocess.check_output(["git","hash-object",path],text=True).strip()==sha, f"Data drift: {path}"
g=next(x for x in registry["generations"] if x["id"]=="IS-G2")
assert g["parent"]=="IS-G1"
n=len(g["required_matches"])*len(e["modes"])*(e["pairs_per_match"]//e["pairs_per_shard"])
with open(os.environ["GITHUB_OUTPUT"],"a") as out:
    print("shards="+json.dumps(list(range(d["shards"]))),file=out)
    print("matches="+json.dumps(list(range(n))),file=out)
