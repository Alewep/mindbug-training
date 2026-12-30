"""Install the exact validated generation-2 artifact without overwriting G1."""
import hashlib
import json
import math
import shutil
from pathlib import Path

src=Path("generation2-candidate")
report_path=Path("generation2-report/generation2-report.json")
dst=Path("assets/models")
expected={
    "eval_small.json":"cda00df0a6ec70d6bb54bf6175953b3ef11ce8afbc3f96f6562f8b6179524334",
    "eval_deep.json":"9f5c54a605cc9dfb3a3f2623c228c392d6d71f4aec5d4c506cceb298c097d855",
    "metrics.json":"092e6276a1a875f1038af66a43972f5564ec74935d083081bcdefabcd230d261",
    "dataset.json":"46df9e7874c7792626325d677bf3b0f3a306309d2a88677cc8f675481fdc21cb",
}
for name,digest in expected.items():
    assert hashlib.sha256((src/name).read_bytes()).hexdigest()==digest, name
assert hashlib.sha256(report_path.read_bytes()).hexdigest()=="000678adb3487bc3d90e57d7db9be4d769f9e3859fd239cad141acdc2b2dfb1e"
meta=json.loads((src/"dataset.json").read_text())
metrics=json.loads((src/"metrics.json").read_text())
report=json.loads(report_path.read_text())
assert report["dataset"]==meta==metrics["dataset"]
assert meta["games_finished"]==meta["games_requested"]==100000
assert meta["depth"]==5 and meta["quiescence"] and meta["worlds"]==2
assert meta["data_revision"]==4 and meta["rules_version"]=="observed_v4_engine_1"
assert len(meta["pool"])==32 and sum(meta["pool"].values())==46
assert hashlib.sha256((dst/"eval_small.json").read_bytes()).hexdigest()==meta["teacher_sha256"]
comparisons={(r["model"],r["mode"]):r for r in report["comparisons"]}
assert set(comparisons)=={(n,m) for n in ("small","deep") for m in ("legacy","q")}
for r in comparisons.values():
    assert r["pairs"]==r["complete_pairs"]==200 and r["capped"]==0
    assert r["wins"]+r["losses"]+r["draws"]==400 and r["paired_bootstrap_95_ci"][0]>.5
manifest=json.loads((dst/"manifest.json").read_text())
entries=[e for e in manifest["models"] if e["id"] in ("small","deep")]
assert {e["id"] for e in entries}=={"small","deep"}
for name,id,architecture in [("small","mlp-g2-s",[582,32,1]),("deep","mlp-g2-l",[582,128,64,32,1])]:
    old=json.loads((dst/f"eval_{name}.json").read_text())
    model=json.loads((src/f"eval_{name}.json").read_text())
    for key in ["schema","rules_version","activation","data_revision","rotation_id","rotation_revision","pool","tokens","phases","zones","stat_names","stat_scale","architecture"]:
        assert model[key]==old[key],key
    assert model["architecture"]==architecture
    score=report["models"][name]["test"]
    assert score==metrics["models"][name]["test"]
    assert math.isfinite(score["accuracy"]) and 0<=score["accuracy"]<=1
    assert score["log_loss"]<metrics["baseline_constant"]["log_loss"]
    entries.append({"id":id,"games_finished":100000,"architecture":architecture,
                    "test_accuracy":score["accuracy"],"test_log_loss":score["log_loss"],
                    "generation":2,"family":"MLP","source_run":52015818540})
    shutil.copyfile(src/f"eval_{name}.json",dst/f"eval_{id}.json")
shutil.copyfile(report_path,dst/"generation2-report.json")
(dst/"manifest.json").write_text(json.dumps({"schema":1,"models":entries},indent=2)+"\n")
print("Validated four embedded networks; G1 unchanged, G2 added.")
