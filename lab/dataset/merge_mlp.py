"""Merge complete deterministic MLP shards; reject protocol or teacher drift."""
import collections,json,hashlib,sys
sys.path.insert(0,str(__import__('pathlib').Path(__file__).resolve().parents[1]))
from generation import generation,protocol_for,teacher_path
from pathlib import Path
g=generation(sys.argv[1] if len(sys.argv)>1 else "minimax/g2")
p=protocol_for(g)
cfg=p["data"];n=cfg["games"];per=cfg["games_per_shard"]
parts=sorted([(json.loads(x.read_text()),x.parent) for x in Path("mlp_data").rglob("dataset.json")],key=lambda t:t[0]["shard"])
assert [m["shard"] for m,_ in parts]==list(range(cfg["shards"]))
base=parts[0][0]
fixed=["schema","rules_version","data_revision","rotation_id","rotation_revision","pool","tokens","phases","stat_names","stat_scale","policy","teacher","teacher_architecture","depth","budget_ms","worlds","quiescence","exploration","seed","shards","perspective","max_positions_per_game","protocol"]
assert base["protocol"]==p and base["teacher"]==g["teacher"]["agent"] and base["depth"]==g["depth"] and base["budget_ms"] is None
out=Path("lab_out");out.mkdir(exist_ok=True)
splits=collections.Counter();search=collections.Counter();wins=[0,0,0];rows=capped=0;seconds=0.0
with (out/"positions.jsonl").open("w") as dest:
    for m,path in parts:
        assert all(m[k]==base[k] for k in fixed)
        assert m["games_requested"]==m["games_finished"]==per
        ids=collections.Counter();local=collections.Counter();previous=-1
        with (path/"positions.jsonl").open() as src:
            for line in src:
                r=json.loads(line);i=r["game"]
                assert m["shard"]*per<=i<(m["shard"]+1)*per and i>=previous
                split="train" if i<n*2/3 else "validation" if i<n*5/6 else "test"
                assert r["split"]==split and r["target"] in (0,.5,1) and r["player"] in (0,1)
                if i!=previous:local[split]+=1
                ids[i]+=1;previous=i;dest.write(line)
        assert len(ids)==per and sum(ids.values())==m["positions"] and all(1<=x<=cfg["max_positions_per_game"] for x in ids.values())
        assert all(local[k]==v for k,v in m["split_games"].items())
        splits.update(local);search.update(m["search"]);wins=[a+b for a,b in zip(wins,m["wins"])]
        rows+=m["positions"];capped+=m["games_capped"];seconds+=m["seconds"]
assert sum(splits.values())==n and sum(wins)==n and search["below_target"]==0 and search["fallback"]==0
meta={k:base[k] for k in fixed}
meta.update(games_requested=n,games_finished=n,games_capped=capped,games_attempted=n+capped,positions=rows,split_games=dict(splits),wins=wins,seconds=seconds,search=dict(search),teacher_sha256=hashlib.sha256(Path(teacher_path(g)).read_bytes()).hexdigest())
(out/"dataset.json").write_text(json.dumps(meta,indent=2))
