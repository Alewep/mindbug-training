"""Paired round-robin Elo, anchored at random=0. Joint Bradley-Terry MAP fit."""
import glob
import itertools
import json
from pathlib import Path
import numpy as np

NAMES=["Random","H","MLP-G1-S","MLP-G1-L","MLP-G2-S","MLP-G2-L"]
MODES=["P1","P1+Q","P5","P5+Q"]
MATCHES=list(itertools.combinations(range(6),2))
P=200
# 0.01 Gaussian precision in natural-log-odds space prevents infinite
# estimates if e.g. a model never loses to Random. Report prior explicitly.
RIDGE=.01
FACTOR=400/np.log(10)
DESIGN=np.zeros((15,5))
for k,(a,b) in enumerate(MATCHES):
    if a: DESIGN[k,a-1]=1
    if b: DESIGN[k,b-1]=-1

def fit(points):
    beta=np.zeros(5)
    for _ in range(100):
        prob=1/(1+np.exp(-np.clip(DESIGN@beta,-50,50)))
        gradient=DESIGN.T@(points-2*P*prob)-RIDGE*beta
        info=DESIGN.T@((2*P*prob*(1-prob))[:,None]*DESIGN)+RIDGE*np.eye(5)
        step=np.linalg.solve(info,gradient)
        beta+=step
        if np.max(np.abs(step))<1e-9: break
    else: raise RuntimeError("Elo fit did not converge")
    return np.r_[0,beta*FACTOR]

files=glob.glob("elo_parts/**/match_*.json",recursive=True)
assert len(files)==60,len(files)
reports={r["job"]:r for f in files for r in [json.loads(Path(f).read_text())]}
assert set(reports)==set(range(60))
out={"names":NAMES,"pairs_per_match":P,"worlds":2,"budget_ms":None,
     "rating_method":"Bradley-Terry logistic fit, Random=0, Gaussian ridge .01 in log-odds space",
     "confidence_method":"2000 bootstrap resamples of common deal IDs across all 15 matches per configuration",
     "configurations":[]}
rng=np.random.default_rng(20261227)
for m,mode in enumerate(MODES):
    matrix=np.zeros((15,P))
    summaries=[]
    missing=0; below=0
    totals={n:{} for n in NAMES}
    for k,(a,b) in enumerate(MATCHES):
        r=reports[m*15+k]
        assert (r["mode"],r["a"],r["b"])==(mode,NAMES[a],NAMES[b])
        assert r["pairs"]==P and r["worlds"]==2 and r["budget_ms"] is None
        assert r["depth"]==(1 if mode.startswith("P1") else 5) and r["quiescence"]==mode.endswith("+Q")
        assert len(r["games"])==2*P
        seen=set(); wins=losses=draws=capped=0
        for g in r["games"]:
            i=g["pair"]; seat=g["a_seat"]; w=g["winner"]
            assert 0<=i<P and seat in (0,1) and (i,seat) not in seen
            assert g["seed"]==1960000000+i*7919
            assert w in (-1,0,1,2)
            seen.add((i,seat))
            if w==-1: capped+=1
            elif w==2: draws+=1;matrix[k,i]+=.5
            elif w==seat: wins+=1;matrix[k,i]+=1
            else: losses+=1
            for name,key in [(NAMES[a],"a_stats"),(NAMES[b],"b_stats")]:
                for field,value in g[key].items():
                    totals[name][field]=totals[name].get(field,0)+value
        assert len(seen)==2*P
        missing+=capped
        summaries.append(dict(a=NAMES[a],b=NAMES[b],wins=wins,losses=losses,draws=draws,capped=capped,seconds=r["seconds"]))
    for name,s in totals.items():
        below+=s.get("below_target",0)
        if name!="Random" and s["choices"]:
            s["mean_depth"]=s["depth_sum"]/s["choices"]
            s["mean_ms"]=s["microseconds"]/s["choices"]/1000
    config=dict(mode=mode,games=15*P*2,capped=missing,below_target=below,
                strict_fixed_depth_valid=missing==0 and below==0,search=totals,matches=summaries)
    if missing==0:
        estimates=fit(matrix.sum(axis=1))
        bootstrap=np.array([fit(matrix[:,rng.integers(0,P,P)].sum(axis=1)) for _ in range(2000)])
        ci=np.percentile(bootstrap,[2.5,97.5],axis=0)
        # Shared deal resampling permits a meaningful direct S-L interval.
        delta=bootstrap[:,4]-bootstrap[:,5]
        config["ranking"]=sorted([dict(model=n,elo=round(float(estimates[i]),2),
            ci95=[round(float(ci[0,i]),2),round(float(ci[1,i]),2)]) for i,n in enumerate(NAMES)],
            key=lambda r:r["elo"],reverse=True)
        config["g2_s_minus_l_elo"]=dict(estimate=float(estimates[4]-estimates[5]),ci95=np.percentile(delta,[2.5,97.5]).tolist())
        config["interpretation"]="strict fixed depth" if below==0 else "descriptive under guardrails; not a strict fixed-depth result"
    else:
        config["interpretation"]="Incomplete games: no Elo published for this configuration"
    out["configurations"].append(config)
    print(json.dumps({k:v for k,v in config.items() if k not in ("matches","search")}),flush=True)
Path("elo-report.json").write_text(json.dumps(out,indent=2)+"\n")
