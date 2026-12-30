"""Validate every paired tournament shard; report performance and uncertainty."""
import json, math, sys, statistics
from collections import Counter, defaultdict
from pathlib import Path
protocol=json.loads(Path("tool/lab/generations/protocol.json").read_text())
ev=protocol["evaluation"]
matches=[("IS-G2/PUCT","IS-G1/UCT"),("IS-G2/PUCT-uniform","IS-G1/UCT"),("IS-G2/PUCT","IS-G2/PUCT-uniform"),("IS-G2/UCT","IS-G1/UCT"),("IS-G2/PUCT","IS-G2/UCT")]
modes=list(ev["modes"])
shards=ev["pairs_per_match"]//ev["pairs_per_shard"]
parts=[json.loads(p.read_text()) for p in Path("lab_matches").rglob("match_*.json")]
assert len(parts)==len(modes)*len(matches)*shards
assert sorted(p["job"] for p in parts)==list(range(len(parts)))
groups=defaultdict(list)
for p in parts:
    assert p["protocol"]==protocol and not p["smoke"]
    j=p["job"];mode=modes[j//(len(matches)*shards)];a,b=matches[j//shards%len(matches)]
    assert (p["mode"],p["a"],p["b"])==(mode,a,b)
    lo=(j%shards)*ev["pairs_per_shard"];hi=lo+ev["pairs_per_shard"]
    assert sorted((r["pair"],r["a_seat"]) for r in p["rows"])==[(i,s) for i in range(lo,hi) for s in range(2)]
    for r in p["rows"]: assert r["seed"]==ev["seed"]+r["pair"]*ev["seed_stride"]
    groups[mode,a,b].extend(p["rows"])
out=[]
for (mode,a,b),rows in sorted(groups.items()):
    counts=Counter();pairs=defaultdict(list);stats=[Counter(),Counter()]
    for r in rows:
        w=r["winner"];assert w in (-1,0,1,2)
        key="capped" if w<0 else "draw" if w==2 else "win" if w==r["a_seat"] else "loss"
        counts[key]+=1;pairs[r["pair"]].append(None if w<0 else .5 if w==2 else float(w==r["a_seat"]))
        stats[0].update(r["a_stats"]);stats[1].update(r["b_stats"])
    assert len(pairs)==ev["pairs_per_match"]
    complete=[sum(x)/2 for x in pairs.values() if len(x)==2 and None not in x]
    n=len(complete);mean=statistics.mean(complete) if n else None
    margin=1.96*statistics.stdev(complete)/math.sqrt(n) if n>1 else None
    ci=[max(0,mean-margin),min(1,mean+margin)] if margin is not None else None
    # Rating difference is descriptive only, not a population-wide Elo rating.
    elo=400*math.log10(mean/(1-mean)) if mean is not None and 0<mean<1 else None
    def metrics(s):
        c=max(1,s["choices"]);it=max(1,s["iterations"])
        return dict(s,mean_ms=s["microseconds"]/c/1000,mean_iterations=s["iterations"]/c,mean_depth=s["depth_sum"]/c,mean_path_depth=s["path_depth_sum"]/it)
    out.append(dict(mode=mode,a=a,b=b,games=len(rows),win=counts["win"],loss=counts["loss"],draw=counts["draw"],capped=counts["capped"],complete_pairs=n,paired_score=mean,approx_95_ci=ci,elo_difference=elo,a_stats=metrics(stats[0]),b_stats=metrics(stats[1])))
report=dict(protocol=protocol,matches=out,automatic_promotion=False)
Path("lab-report.json").write_text(json.dumps(report,indent=2))
print(json.dumps(report,indent=2))
