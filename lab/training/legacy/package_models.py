"""Install only validated complete V4 training results into app assets."""
import json
import math
import shutil
from pathlib import Path

src=Path("lab_out")
dst=Path("assets/models")
meta=json.loads((src/"dataset.json").read_text())
metrics=json.loads((src/"metrics.json").read_text())
tournament=json.loads((src/"tournament.json").read_text())
assert meta["games_requested"]==meta["games_finished"]==100000
assert meta["data_revision"]==4 and meta["rules_version"]=="observed_v4_engine_1"
assert len(meta["pool"])==32 and sum(meta["pool"].values())==46
assert metrics["dataset"]==meta
assert tournament["pairs_per_match"]==100 and len(tournament["matches"])==8
assert all(m["wins"]+m["losses"]+m["draws"]+m["capped"]==200 and m["complete_pairs"]>0 for m in tournament["matches"])
dst.mkdir(parents=True,exist_ok=True)
entries=[]
for name,architecture in [("small",[582,32,1]),("deep",[582,128,64,32,1])]:
    path=src/f"eval_{name}.json"
    model=json.loads(path.read_text())
    report=metrics["models"][name]
    assert model["schema"]==3 and model["architecture"]==architecture
    for key in ["data_revision","rotation_id","rotation_revision","pool","tokens","phases","rules_version"]:
        assert model[key]==meta[key]
    accuracy=report["test"]["accuracy"]
    assert accuracy is not None and math.isfinite(accuracy) and 0<=accuracy<=1
    assert report["test"]["log_loss"]<metrics["baseline_constant"]["log_loss"], "Model failed held-out baseline"
    entries.append({"id":name,"games_finished":100000,"architecture":architecture,
                    "test_accuracy":accuracy,"test_log_loss":report["test"]["log_loss"]})
    shutil.copyfile(path,dst/path.name)
(dst/"manifest.json").write_text(json.dumps({"schema":1,"models":entries},indent=2)+"\n")
for name in ["dataset.json","metrics.json","tournament.json"]:
    shutil.copyfile(src/name,dst/name)
print("Validated and packaged both trained models.")
