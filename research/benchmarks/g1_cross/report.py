"""Full round robin, paired seed bootstrap; separate Elo scales per protocol."""
import json, math, random, itertools
from pathlib import Path
from statistics import mean

names=['MM/MM-S','MM/MM-L','MM/IS-S','MM/IS-L','IS/MM-S','IS/MM-L','IS/IS-S','IS/IS-L']
matches=list(itertools.combinations(range(8),2))
parts=[json.loads(p.read_text()) for p in Path('cross_parts').rglob('cross_*.json')]
assert sorted(p['job'] for p in parts)==list(range(56)), 'Missing/duplicate jobs'
summary=[]
def ci(values):
    rng=random.Random(741)
    samples=sorted(mean(rng.choices(values,k=len(values))) for _ in range(10000))
    return [samples[250],samples[9749]]
def rating(p):
    return 400*math.log10(p/(1-p)) if 0<p<1 else None
for mode in ['depth2','time50']:
    selected=[p for p in parts if p['mode']==mode]
    assert len(selected)==28
    matrix=[[None]*8 for _ in range(8)]
    all_pairs={}
    totals=[{} for _ in names]
    matches_out=[]
    incomplete=0
    for p in selected:
        a,b=p['a'],p['b']
        assert (a,b)==matches[p['job']%28] and p['names']==names
        assert p['job']//28==int(mode=='time50') and not p['smoke'] and not p['quiescence']
        assert p['depth']==(2 if mode=='depth2' else 25) and p['budget_ms']==(None if mode=='depth2' else 50)
        rows=p['rows']
        assert len(rows)==400 and {(r['pair'],r['a_seat']) for r in rows}=={(i,s) for i in range(200) for s in [0,1]}
        assert all(r['seed']==1880000000+r['pair']*7919 and r['winner'] in [-1,0,1,2] for r in rows)
        capped=sum(r['winner']<0 for r in rows)
        incomplete+=capped
        wins=sum(r['winner']==r['a_seat'] for r in rows)
        draws=sum(r['winner']==2 for r in rows)
        losses=400-wins-draws-capped
        record=dict(a=names[a],b=names[b],wins=wins,losses=losses,draws=draws,incomplete=capped)
        if not capped:
            per=[mean(.5 if r['winner']==2 else float(r['winner']==r['a_seat']) for r in rows if r['pair']==i) for i in range(200)]
            rate=mean(per)
            all_pairs[a,b]=per
            all_pairs[b,a]=[1-x for x in per]
            matrix[a][b]=rate
            matrix[b][a]=1-rate
            record.update(score=rate,ci95=ci(per),elo_difference=rating(rate))
        matches_out.append(record)
        for k,side in [(a,'a_stats'),(b,'b_stats')]:
            for r in rows:
                for key,val in r[side].items():
                    totals[k][key]=totals[k].get(key,0)+val
    result=dict(mode=mode,games=11200,incomplete=incomplete,matchups=matches_out,matrix=matrix)
    stats=[]
    for i,s in enumerate(totals):
        n=s['choices']
        stats.append(dict(agent=names[i],**s,mean_ms=s['microseconds']/n/1000,mean_depth=s['depth_sum']/n,mean_iterations=s['iterations']/n,mean_path_depth=s['path_depth_sum']/s['iterations'] if s['iterations'] else None))
    result['stats']=stats
    result['minimax_P2_complete']=None if mode!='depth2' else all(s['below_target']==0 for s in totals[:4])
    if not incomplete:
        # Bradley-Terry with weak ridge; mean rating fixed to 1000 in each protocol.
        x=[0.]*8
        for _ in range(2000):
            grad=[-.0001*v for v in x]
            for a,b in matches:
                pred=1/(1+math.exp(x[b]-x[a]))
                delta=matrix[a][b]-pred
                grad[a]+=delta
                grad[b]-=delta
            x=[v+.15*g for v,g in zip(x,grad)]
        result['elo']={n:1000+400*v/math.log(10) for n,v in zip(names,x)}
        result['mean_score']={n:mean(v for v in matrix[i] if v is not None) for i,n in enumerate(names)}
        contrasts=[]
        for size in [0,1]:
            mm_mm,mm_is,is_mm,is_is=size,size+2,size+4,size+6
            common=[i for i in range(8) if i not in [mm_mm,mm_is,is_mm,is_is]]
            def effect(a,b):
                return [mean(all_pairs[a,j][p]-all_pairs[b,j][p] for j in common) for p in range(200)]
            mm=effect(mm_is,mm_mm)
            ism=effect(is_is,is_mm)
            interaction=[a-b for a,b in zip(ism,mm)]
            def summarize(values): return dict(delta=mean(values),ci95=ci(values))
            contrasts.append(dict(size=['S','L'][size],common_opponents=[names[j] for j in common],
              ismcts_training_effect_on_minimax=summarize(mm),ismcts_training_effect_on_ismcts=summarize(ism),
              interaction=summarize(interaction),
              direct_minimax_native_vs_foreign=dict(score=matrix[mm_mm][mm_is],ci95=ci(all_pairs[mm_mm,mm_is])),
              direct_ismcts_native_vs_foreign=dict(score=matrix[is_is][is_mm],ci95=ci(all_pairs[is_is,is_mm]))))
        result['contrasts']=contrasts
    summary.append(result)
    print('RESULT '+json.dumps(result),flush=True)
Path('g1-cross-report.json').write_text(json.dumps(dict(names=names,summary=summary,parts=parts),indent=2))
