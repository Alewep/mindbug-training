import json
from pathlib import Path
from statistics import mean

rows=[]
for p in Path("depth_parts").rglob("screenshot_depth_*.json"):
    d=json.loads(p.read_text())
    assert len(d["rows"])==120, p
    rows.extend(d["rows"])
assert len(rows)==960
assert len({(r["model"],r["quiescence"],r["variant"],r["requested_depth"]) for r in rows})==960
summary=[]
for model in ["small","deep","mlp-g2-s","mlp-g2-l"]:
    for q in [False,True]:
        for depth in [1,3,5,7,9]:
            batch=[r for r in rows if (r["model"],r["quiescence"],r["requested_depth"])==(model,q,depth)]
            exact=[r for r in batch if r["depth"]==depth]
            assert len(batch)==24
            def drone(r):
                return next(a["percent"] for a in r["actions"] if a["kind"]=="attack" and a["card"]=="olive_drones")
            def guardian(r):
                return next(a["percent"] for a in r["actions"] if a["kind"]=="play" and a["card"]=="peach_guardian")
            s=dict(model=model,q=q,depth=depth,complete=len(exact),actual_depths=[r["depth"] for r in batch],
                mean_drone=mean(map(drone,exact)) if exact else None,
                mean_guardian=mean(map(guardian,exact)) if exact else None,
                mean_gap=mean(r["actions"][0]["percent"]-drone(r) for r in exact) if exact else None,
                best_drone=sum(r["actions"][0]["kind"]=="attack" and r["actions"][0]["card"]=="olive_drones" for r in exact),
                mean_ms=mean(r["ms"] for r in batch),
                traces=[{"variant":r["variant"],"root":t["root"],"verified":t["verified"]} for r in exact for t in r["traces"]])
            summary.append(s)
            print("DEPTH_RESULT "+json.dumps(s,separators=(",",":")))
# Same subset of reconstructions completed at every requested depth per model/mode.
paired=[]
for model in ["small","deep","mlp-g2-s","mlp-g2-l"]:
    for q in [False,True]:
        batch=[r for r in rows if (r["model"],r["quiescence"])==(model,q)]
        ids={v for v in range(24) if all(r["depth"]==r["requested_depth"] for r in batch if r["variant"]==v)}
        for depth in [1,3,5,7,9]:
            cohort=[r for r in batch if r["variant"] in ids and r["requested_depth"]==depth]
            item=dict(model=model,q=q,depth=depth,n=len(cohort),
                drone=mean(map(drone,cohort)) if cohort else None,
                gap=mean(r["actions"][0]["percent"]-drone(r) for r in cohort) if cohort else None)
            paired.append(item)
            print("PAIRED_RESULT "+json.dumps(item,separators=(",",":")))
Path("depth_summary.json").write_text(json.dumps({"summary":summary,"paired":paired,"rows":rows},indent=2))
