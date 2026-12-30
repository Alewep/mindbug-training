"""Verify all 40 shards, then concatenate in global game/split order."""
import collections
import glob
import json
from pathlib import Path

N=100000
S=40
PER=N//S
files=sorted(Path(p) for p in glob.glob("shards/**/dataset.json",recursive=True))
assert len(files)==S
parts=sorted([(json.loads(p.read_text()),p.parent) for p in files],key=lambda t:t[0]["shard"])
assert [m["shard"] for m,_ in parts]==list(range(S))
base=parts[0][0]
fixed=["schema","rules_version","data_revision","rotation_id","rotation_revision","pool","tokens","phases",
       "stat_names","stat_scale","policy","teacher","family","generation","depth","budget_ms","iterations_per_choice",
       "quiescence","exploration","seed","shards","perspective","max_positions_per_game"]
assert base["depth"]==2 and base["quiescence"] is False and base["shards"]==S
assert base["teacher"]=="H" and base["generation"]==1 and base["family"]=="ISMCTS"
assert base["iterations_per_choice"]==600 and base["exploration"]==.15 and base["budget_ms"] is None
out=Path("lab_out")
out.mkdir(exist_ok=True)
splits=collections.Counter()
search=collections.Counter()
wins=[0,0,0]
rows=0
capped=0
seconds=0.0
with (out/"positions.jsonl").open("w") as dest:
    for m,p in parts:
        assert all(m[k]==base[k] for k in fixed)
        assert m["games_requested"]==m["games_finished"]==PER
        assert m["games_attempted"]==PER+m["games_capped"]
        assert sum(m["wins"])==PER
        ids=collections.Counter()
        local_splits=collections.Counter()
        previous=-1
        local_rows=0
        with (p/"positions.jsonl").open() as src:
            for line in src:
                r=json.loads(line)
                i=r["game"]
                assert m["shard"]*PER<=i<(m["shard"]+1)*PER and i>=previous
                expected="train" if i<N*2/3 else "validation" if i<N*5/6 else "test"
                assert r["split"]==expected and r["target"] in (0,.5,1) and r["player"] in (0,1)
                if i!=previous: local_splits[expected]+=1
                ids[i]+=1
                previous=i
                local_rows+=1
                dest.write(line)
        assert len(ids)==PER and all(1<=n<=16 for n in ids.values())
        assert local_rows==m["positions"]
        assert all(local_splits[k]==m["split_games"][k] for k in m["split_games"])
        splits.update(local_splits)
        search.update(m["search"])
        wins=[a+b for a,b in zip(wins,m["wins"])]
        rows+=local_rows
        capped+=m["games_capped"]
        seconds+=m["seconds"]
        print("Verified shard",m["shard"],"positions",local_rows,flush=True)
assert sum(splits.values())==N and sum(wins)==N
assert search["choices"]>0 and search["iterations"]==600*search["choices"]
assert search["fallback"]==0 and search["q_nodes"]==0
meta={k:base[k] for k in fixed}
meta.update(games_requested=N,games_finished=N,games_capped=capped,games_attempted=N+capped,
            positions=rows,split_games=dict(splits),wins=wins,seconds=seconds,search=dict(search))
(out/"dataset.json").write_text(json.dumps(meta,indent=2))
print("MERGED",json.dumps(meta),flush=True)
