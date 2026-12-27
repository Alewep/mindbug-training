import json, random, math
from pathlib import Path
from statistics import mean

protocols=['time50','time250','depth5']
parts=[json.loads(p.read_text()) for p in Path('leaf_parts').rglob('leaf_study_*.json')]
assert sorted(p['job'] for p in parts)==list(range(30)), 'Missing/duplicate shards'
assert all(not p['smoke'] and len(p['rows'])==40 for p in parts)
out=[]
for mode in protocols:
    rows=[r for p in parts if p['protocol']==mode for r in p['rows']]
    assert len(rows)==400
    assert {(r['pair'],r['ismcts_seat']) for r in rows}=={(i,s) for i in range(200) for s in [0,1]}
    assert all(r['seed']==1770000000+r['pair']*7919 for r in rows)
    incomplete=sum(r['winner']<0 for r in rows)
    wins=sum(r['winner']==r['ismcts_seat'] for r in rows)
    draws=sum(r['winner']==2 for r in rows)
    losses=len(rows)-incomplete-wins-draws
    def score(r): return .5 if r['winner']==2 else float(r['winner']==r['ismcts_seat'])
    result=dict(protocol=mode,games=len(rows),wins=wins,losses=losses,draws=draws,incomplete=incomplete)
    if not incomplete:
        by_pair=[mean(score(r) for r in rows if r['pair']==i) for i in range(200)]
        rate=mean(by_pair)
        rng=random.Random(741)
        bs=sorted(mean(rng.choices(by_pair,k=200)) for _ in range(20000))
        lo,hi=bs[500],bs[19499]
        result.update(score=rate,ci95=[lo,hi],elo=400*math.log10(rate/(1-rate)) if 0<rate<1 else None)
    for agent in ['ismcts','minimax']:
        sums={k:sum(r[agent][k] for r in rows) for k in rows[0][agent]}
        n=sums['choices']
        result[agent]=dict(sums,mean_ms=sums['microseconds']/n/1000 if n else None,mean_depth=sums['depth_sum']/n if n else None,mean_iterations=sums['iterations']/n if n else None,mean_path_depth=sums['path_depth_sum']/sums['iterations'] if sums['iterations'] else None)
    result['equal_depth_complete']=mode!='depth5' or result['minimax']['below_target']==0
    out.append(result)
    print('RESULT '+json.dumps(result),flush=True)
Path('ismcts-leaf-report.json').write_text(json.dumps(dict(summary=out,parts=parts),indent=2))
