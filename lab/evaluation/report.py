"""Validate every paired tournament shard; report performance and uncertainty."""
import json, math, sys, statistics, csv, os
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from generation import generation
from collections import Counter, defaultdict
from pathlib import Path
protocol=json.loads(Path("lab/protocol.json").read_text())
ev=protocol["evaluation"]
config=generation(sys.argv[1])
matches=[tuple(x) for x in config["required_matches"]]
modes=list(ev["modes"])
shards=ev["pairs_per_match"]//ev["pairs_per_shard"]
parts=[json.loads(p.read_text()) for p in Path("lab_matches").rglob("match_*.json")]
assert len(parts)==len(modes)*len(matches)*shards
assert sorted(p["job"] for p in parts)==list(range(len(parts)))
groups=defaultdict(list)
for p in parts:
    assert p["protocol"]==protocol and p["generation"]==sys.argv[1] and not p["smoke"]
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
if config["backend"]=="erpv":
    training=json.loads(Path("erpv_result/metrics.json").read_text())
    assert training["schema"]["protocol"]==protocol and not training["smoke"]
else:
    training=json.loads(Path("lab_out/metrics.json").read_text())
    assert training["dataset"]["protocol"]==protocol and training["dataset"]["games_finished"]==protocol["data"]["games"]
from select_teacher import select
champion=select(config,protocol,out)
report=dict(training=training,generation=config['id'],family=config['family'],network=config['network'],parent=config['parent'],protocol=protocol,run_id=os.environ.get('GITHUB_RUN_ID'),commit=os.environ.get('GITHUB_SHA'),matches=out,teacher_candidate=champion,automatic_promotion=False)
Path("champion.json").write_text(json.dumps(champion,indent=2)+"\n")
Path("lab-report.json").write_text(json.dumps(report,indent=2))
print(json.dumps(report,indent=2))

def pct(x):
    return "—" if x is None else f"{100*x:.1f}%"
def num(x):
    return "—" if x is None else f"{x:+.0f}"
header=["Budget","Agent A","Agent B","Games","W/L/D","Capped","Paired score","95% CI","ΔElo","Sim A/B"]
table=[]
for r in out:
    ci=r["approx_95_ci"]
    table.append([r["mode"],r["a"],r["b"],str(r["games"]),f'{r["win"]}/{r["loss"]}/{r["draw"]}',str(r["capped"]),pct(r["paired_score"]),"—" if ci is None else " – ".join(map(pct,ci)),num(r["elo_difference"]),f'{r["a_stats"]["mean_iterations"]:.0f}/{r["b_stats"]["mean_iterations"]:.0f}'])
md="# "+config["id"]+" — "+config["network"]+"\n\n"
if report["run_id"]:md+="[Run](https://github.com/"+os.environ.get("GITHUB_REPOSITORY","Alewep/mindbug-training")+"/actions/runs/"+report["run_id"]+") · "+str(report["commit"])[:8]+"\n\n"
if config["backend"]=="erpv":
    test=training["test"]
    md+=f'Parties : {training["games"]:,} · Positions : {training["rows"]:,} · Paramètres : {training["parameters"]:,} · Epoch : {training["best_epoch"]}\\n\\n'.replace('\\n','\n')
    md+=f'Value accuracy : {pct(test["value_accuracy"])} · Log-loss : {test["value_log_loss"]:.4f} · Policy top-1 : {pct(test["policy_top1"])}\\n\\n'.replace('\\n','\n')
else:
    meta=training["dataset"]
    md+=f'Parties : {meta["games_finished"]:,} · Positions : {meta["positions"]:,}\\n\\n'.replace('\\n','\n')
    for name,m in training["models"].items():
        md+=f'{name}: Value {pct(m["test"]["accuracy"])} · Log-loss {m["test"]["log_loss"]:.4f}\\n\\n'.replace('\\n','\n')
md+="Teacher candidat "+config["family"]+": **"+champion["agent"]+"**\\n\\n".replace('\\n','\n')
md+="| "+" | ".join(header)+" |\n| "+" | ".join(["---"]*len(header))+" |\n"
md+="".join("| "+" | ".join(row)+" |\n" for row in table)
md+="\nPaired score: complete seed pairs only. ΔElo is descriptive; no automatic promotion.\n"
Path("lab-report.md").write_text(md)
with Path("lab-report.csv").open("w",newline="") as f:
    w=csv.writer(f);w.writerow(header);w.writerows(table)
if os.environ.get("GITHUB_STEP_SUMMARY"):
    with open(os.environ["GITHUB_STEP_SUMMARY"],"a") as f:f.write(md)
