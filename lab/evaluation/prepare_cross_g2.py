"""Pin the exact inputs and produce the cross-tournament job matrix."""
import json, hashlib, subprocess, os
from pathlib import Path
from itertools import combinations
p=json.loads(Path("lab/protocol.json").read_text())
c=json.loads(Path("lab/evaluation/cross-g2-p5.json").read_text())
assert p["version"]==c["protocol"] and c["depth"]==5
assert len(p["evaluation"]["modes"])==1 and p["evaluation"]["modes"]["depth5"]=={"depth":5,"millis":None,"iterations":600}
assert p["evaluation"]["quiescence"] is False and p["generation"]["worlds"]==2
ev=p["evaluation"]
assert ev["pairs_per_match"]==200 and ev["pairs_per_shard"]==25
for path,sha in p["data"]["blobs"].items():
    assert subprocess.check_output(["git","hash-object",path],text=True).strip()==sha
agents=c["agents"];names=[a["id"] for a in agents]
assert len(names)==len(set(names))==6
assert c["required_matches"]==[list(x) for x in combinations(names,2)]
hashes={}
for a in agents:
    path=Path(a["path"]);sha=hashlib.sha256(path.read_bytes()).hexdigest()
    assert a.get("sha256",sha)==sha, f"Weight drift: {path}"
    if "blob" in a: assert subprocess.check_output(["git","hash-object",str(path)],text=True).strip()==a["blob"]
    hashes[str(path)]=sha
Path("cross-weights.json").write_text(json.dumps(hashes,indent=2)+"\n")
print(json.dumps(hashes,indent=2))
shards=ev["pairs_per_match"]//ev["pairs_per_shard"]
with open(os.environ["GITHUB_OUTPUT"],"a") as out:
    print("jobs="+json.dumps(list(range(len(c["required_matches"])*shards))),file=out)
    print("smoke="+json.dumps([i*shards for i in range(len(c["required_matches"]))]),file=out)
