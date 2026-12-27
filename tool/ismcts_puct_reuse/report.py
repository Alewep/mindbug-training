import json, random, math, itertools
from pathlib import Path
from statistics import mean

names=['UCT','PUCT-extra2','PUCT-reuse1','PUCT-reuse2','Minimax']
matches=list(itertools.combinations(range(5),2))
parts=[json.loads(p.read_text()) for p in Path('reuse_parts').rglob('reuse_*.json')]
assert sorted(p['job'] for p in parts)==list(range(10))
matrix=[[None]*5 for _ in names]
summary=[]
totals=[{} for _ in names]
for part in sorted(parts,key=lambda p:p['job']):
    a,b=part['a'],part['b']
    assert (a,b)==matches[part['job']] and part['names']==names
    assert not part['smoke'] and part['budget_ms']==50 and part['depth']==25
    rows=part['rows']
    assert len(rows)==400 and {(r['pair'],r['a_seat']) for r in rows}=={(i,s) for i in range(200) for s in [0,1]}
    assert all(r['seed']==1920000000+r['pair']*7919 and r['winner'] in [-1,0,1,2] for r in rows)
    incomplete=sum(r['winner']<0 for r in rows)
    wins=sum(r['winner']==r['a_seat'] for r in rows)
    draws=sum(r['winner']==2 for r in rows)
    rec=dict(a=names[a],b=names[b],wins=wins,losses=400-wins-draws-incomplete,draws=draws,incomplete=incomplete)
    if not incomplete:
        values=[mean(.5 if r['winner']==2 else float(r['winner']==r['a_seat']) for r in rows if r['pair']==i) for i in range(200)]
        rate=mean(values)
        rng=random.Random(741)
        bs=sorted(mean(rng.choices(values,k=len(values))) for _ in range(10000))
        rec.update(score=rate,ci95=[bs[250],bs[9749]])
        matrix[a][b]=rate
        matrix[b][a]=1-rate
    summary.append(rec)
    for k,side in [(a,'a_stats'),(b,'b_stats')]:
        for r in rows:
            for key,val in r[side].items():
                totals[k][key]=totals[k].get(key,0)+val
stats=[]
for name,s in zip(names,totals):
    n=s['choices']
    stats.append(dict(agent=name,**s,mean_ms=s['microseconds']/n/1000,mean_depth=s['depth_sum']/n,mean_iterations=s['iterations']/n,mean_path_depth=s['path_depth_sum']/s['iterations'] if s['iterations'] else None,mean_prior_evaluations=s['prior_evaluations']/n))
result=dict(games=4000,matchups=summary,matrix=matrix,stats=stats)
if all(not r['incomplete'] for r in summary):
    x=[0.]*5
    for _ in range(2000):
        grad=[-.0001*v for v in x]
        for a,b in matches:
            delta=matrix[a][b]-1/(1+math.exp(x[b]-x[a]))
            grad[a]+=delta
            grad[b]-=delta
        x=[v+.15*g for v,g in zip(x,grad)]
    result['elo']={n:1000+400*v/math.log(10) for n,v in zip(names,x)}
print('RESULT '+json.dumps(result),flush=True)
Path('puct-reuse-report.json').write_text(json.dumps(result,indent=2))
