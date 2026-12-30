"""Paired inference, with independent deal seeds as the sampling unit."""
import collections
import glob
import json
import math
import random
import statistics
from pathlib import Path

N = 1000
SHARDS = 8
BOOTSTRAP = 20000
PRACTICAL = .03

def quantile(values, q):
    v = sorted(values)
    i = (len(v)-1)*q
    a = int(i)
    return v[a] + (v[min(a+1,len(v)-1)]-v[a])*(i-a)

def analyze(protocol, records):
    depth, budget = (25,250) if protocol=="time" else (5,2000)
    assert len(records)==SHARDS
    assert {r["shard"] for r in records}==set(range(SHARDS))
    pairs=collections.defaultdict(list)
    totals={key:collections.Counter() for key in ("q","legacy")}
    counts=collections.Counter()
    for r in records:
        assert (r["depth"],r["budget_ms"],r["worlds"],r["model"],r["pairs"])==(depth,budget,2,"small",N)
        for g in r["rows"]:
            assert g["pair"]%SHARDS==r["shard"]
            assert g["seed"]==1100000000+(0 if protocol=="time" else 1000000)+g["pair"]*7919
            assert g["winner"] in (-1,0,1,2)
            result="unfinished" if g["winner"]==-1 else "draw" if g["winner"]==2 else "q_win" if g["winner"]==g["q_seat"] else "legacy_win"
            counts[result]+=1
            points={"q_win":1.0,"legacy_win":0.0,"draw":.5,"unfinished":None}[result]
            pairs[g["pair"]].append((g["q_seat"],points))
            for key in totals: totals[key].update(g[key])
    assert set(pairs)==set(range(N))
    for games in pairs.values(): assert len(games)==2 and {g[0] for g in games}=={0,1}
    scores=[sum(x[1] for x in games)/2 for games in pairs.values() if all(x[1] is not None for x in games)]
    if not scores: raise ValueError("No complete pairs")
    mean=statistics.mean(scores)
    # Bootstrap the whole pair, not individual games, preserving correlation.
    rng=random.Random(20261226)
    boot=[statistics.mean(rng.choices(scores,k=len(scores))) for _ in range(BOOTSTRAP)]
    lo,hi=quantile(boot,.025),quantile(boot,.975)
    lower=(counts["q_win"]+.5*counts["draw"])/(2*N)
    upper=lower+counts["unfinished"]/(2*N)
    perf={}
    for key,s in totals.items():
        n=s["choices"]
        perf[key]={**s,"mean_completed_depth":s["depth_sum"]/n,"mean_ms":s["microseconds"]/n/1000,
                   "mean_nodes":s["nodes"]/n,"below_target_rate":s["below_target"]/n,
                   "fallback_rate":s["depth_zero"]/n,"over_budget_rate":s["over_budget"]/n}
    valid=counts["unfinished"]==0 and (protocol!="depth" or all(s["below_target"]==0 for s in totals.values()))
    if not valid: conclusion="inconclusive_protocol_deviations"
    elif lo>.5 and mean>=.5+PRACTICAL: conclusion="benefit"
    elif hi<.5 and mean<=.5-PRACTICAL: conclusion="harm"
    elif lo>=.5-PRACTICAL and hi<=.5+PRACTICAL: conclusion="practical_equivalence"
    else: conclusion="inconclusive"
    return {"protocol":protocol,"primary":protocol=="time","games":2*N,"complete_pairs":len(scores),
            "counts":dict(counts),"q_score":mean,"paired_bootstrap_95_ci":[lo,hi],
            "all_games_score_bounds":[lower,upper],
            "practical_threshold_points":PRACTICAL*100,"valid_protocol":valid,
            "conclusion":conclusion,"performance":perf,
            "pair_score_distribution":dict(collections.Counter(scores))}

records=[json.loads(Path(p).read_text()) for p in sorted(glob.glob("study-input/**/study_*.json",recursive=True))]
assert len(records)==SHARDS*2, "Missing or duplicate shards"
report={p:analyze(p,[r for r in records if r["protocol"]==p]) for p in ("time","depth")}
Path("quiescence_study_report.json").write_text(json.dumps(report,indent=2))
print(json.dumps(report,indent=2))
