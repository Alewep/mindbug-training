"""Validate every paired tournament shard; report performance and uncertainty."""
import json, math, sys, statistics, csv, os
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))

from collections import Counter, defaultdict
from pathlib import Path
protocol=json.loads(Path("lab/protocol.json").read_text())
ev=protocol["evaluation"]
config=json.loads(Path("lab/evaluation/cross-g2-p5.json").read_text())
matches=[tuple(x) for x in config["required_matches"]]
modes=list(ev["modes"])
shards=ev["pairs_per_match"]//ev["pairs_per_shard"]
parts=[json.loads(p.read_text()) for p in Path("lab_matches").rglob("match_*.json")]
assert len(parts)==len(modes)*len(matches)*shards
assert sorted(p["job"] for p in parts)==list(range(len(parts)))
groups=defaultdict(list)
for p in parts:
    assert p["protocol"]==protocol and p["generation"]==config["id"] and not p["smoke"]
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

# All six agents are rated on the same complete round robin, mean Elo 1000.
# Fit logistic Bradley–Terry probabilities to paired points (draw = half).
names=[a["id"] for a in config["agents"]]
assert len(names)==6 and len(out)==15 and sum(r["games"] for r in out)==6000
assert all(r["capped"]==0 and r["complete_pairs"]==ev["pairs_per_match"] and r["a_stats"]["fallback"]==r["b_stats"]["fallback"]==0 for r in out)
index={a:i for i,a in enumerate(names)}
games=[(index[r["a"]],index[r["b"]],r["games"],r["win"]+.5*r["draw"]) for r in out]
n=len(names);theta=[0.0]*n
totals=[0]*n;points=[0.0]*n
for a,b,g,w in games:
    totals[a]+=g;totals[b]+=g;points[a]+=w;points[b]+=g-w
for step in range(10000):
    grad=[0.0]*n
    for a,b,g,w in games:
        prob=1/(1+math.exp(max(-700,min(700,theta[b]-theta[a]))))
        delta=w-g*prob;grad[a]+=delta;grad[b]-=delta
    if max(abs(x) for x in grad)<1e-8: break
    theta=[t+d/g for t,d,g in zip(theta,grad,totals)]
else: raise RuntimeError("Elo fit did not converge; inspect separation")
center=statistics.mean(theta)
ratings=[dict(agent=a,elo=1000+400/math.log(10)*(theta[i]-center),score=points[i]/totals[i],games=totals[i]) for i,a in enumerate(names)]
ratings.sort(key=lambda r:-r["elo"])
matrix={a:{} for a in names}
for r in out:
    matrix[r["a"]][r["b"]]=r["paired_score"]
    matrix[r["b"]][r["a"]]=1-r["paired_score"]
import hashlib,subprocess
weights=[]
for a in config["agents"]:
    path=Path(a["path"]);sha=hashlib.sha256(path.read_bytes()).hexdigest()
    assert a.get("sha256",sha)==sha
    if "blob" in a: assert subprocess.check_output(["git","hash-object",str(path)],text=True).strip()==a["blob"]
    weights.append(dict(a,sha256=sha))
report=dict(id=config["id"],protocol=protocol,run_id=os.environ.get("GITHUB_RUN_ID"),commit=os.environ.get("GITHUB_SHA"),agents=weights,ratings=ratings,matrix=matrix,matches=out,automatic_promotion=False)
Path("cross-report.json").write_text(json.dumps(report,indent=2)+"\n")
print("RESULT "+json.dumps(report))
def pct(v):return f"{100*v:.2f}%"
md="# Tournoi croisé G2 · P5 · 6 000 parties\n\n"
md+="Elo Bradley–Terry, moyenne 1000, 2 000 parties par agent. Sans limite de temps ; 600 simulations ISMCTS, deux mondes Minimax, sans Q. P du nom = profondeur d'entraînement ; tous jouent à P5.\n\n"
md+="| Rang | Agent | Elo | Score | Parties |\n|---:|---|---:|---:|---:|\n"
for i,r in enumerate(ratings,1):md+=f"| {i} | {r['agent']} | {r['elo']:.1f} | {pct(r['score'])} | {r['games']} |\n"
md+="\n| A | B | V/D/N | Score A | IC 95% apparié | ms A/B |\n|---|---|---|---:|---|---|\n"
for r in out:
    ci=" – ".join(map(pct,r["approx_95_ci"]))
    md+=f"| {r['a']} | {r['b']} | {r['win']}/{r['loss']}/{r['draw']} | {pct(r['paired_score'])} | {ci} | {r['a_stats']['mean_ms']:.2f}/{r['b_stats']['mean_ms']:.2f} |\n"
Path("cross-report.md").write_text(md)
with Path("cross-ratings.csv").open("w",newline="") as f:
    w=csv.DictWriter(f,fieldnames=["agent","elo","score","games"]);w.writeheader();w.writerows(ratings)
with Path("cross-matrix.csv").open("w",newline="") as f:
    w=csv.writer(f);w.writerow(["agent",*names])
    for a in names:w.writerow([a,*[matrix[a].get(b,"") for b in names]])
if os.environ.get("GITHUB_STEP_SUMMARY"):
    with open(os.environ["GITHUB_STEP_SUMMARY"],"a") as f:f.write(md)
