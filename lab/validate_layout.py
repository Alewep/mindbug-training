"""Check migration invariants without running training or changing the repository."""
import json,re,subprocess
from pathlib import Path
assert not Path("tool").exists(), "old tool tree still present"
base=Path("lab")
registry=json.loads((base/"registry.json").read_text())
protocol=json.loads((base/"protocol.json").read_text())
for rel in registry["generations"]:
    path=base/rel
    cfg=json.loads(path.read_text())
    if cfg["parent"]:
        assert (base/"generations"/(cfg["parent"]+".json")).is_file()
    if cfg["backend"]=="erpv":
        assert cfg["protocol"]==protocol["version"]
        assert cfg["required_matches"]
        assert Path(cfg["workflow"]).is_file()
for path,sha in protocol["data"]["blobs"].items():
    assert subprocess.check_output(["git","hash-object",path],text=True).strip()==sha
for root in (Path("lab"),Path("lib"),Path("test")):
    for path in root.rglob("*.dart"):
        for target in re.findall(r"^\s*(?:import|export|part)\s+['\"]([^'\"]+)['\"]",path.read_text(),re.M):
            if ":" not in target:
                assert (path.parent/target).is_file(), f"{path}: missing {target}"
for path in Path(".github/workflows").glob("*.yml"):
    for target in re.findall(r"(?<![\w/])(?:lab|scripts)/[\w./-]+\.(?:dart|py|sh|kt)",path.read_text()):
        assert Path(target).is_file(), f"{path}: missing {target}"
print("Lab layout, generation registry, pinned data, imports and workflow paths OK")
