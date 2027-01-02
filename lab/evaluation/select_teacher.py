"""Choose the strongest agent of ONE family and generation, on complete fixed-depth games."""
import hashlib,os
from pathlib import Path
def select(config,protocol,rows):
    candidates=config["candidates"]
    depth=config["depth"]
    assert len(candidates)>=2 and len(set(candidates))==len(candidates)
    assert all(c.endswith(f'-G{config["generation"]}-P{depth}') for c in candidates)
    assert all(c.startswith("MINIMAX-") if config["family"]=="minimax" else c.startswith(("UCT-","PUCT-")) for c in candidates)
    assert len(protocol["evaluation"]["modes"])==1
    mode,settings=next(iter(protocol["evaluation"]["modes"].items()))
    assert settings["millis"] is None and settings["depth"]==depth
    scores={c:[] for c in candidates}
    for i,a in enumerate(candidates):
        for b in candidates[i+1:]:
            found=[r for r in rows if r["mode"]==mode and {r["a"],r["b"]}=={a,b}]
            assert len(found)==1
            r=found[0]
            assert r["capped"]==0 and r["complete_pairs"]==protocol["evaluation"]["pairs_per_match"]
            assert r["a_stats"]["fallback"]==r["b_stats"]["fallback"]==0
            s=r["paired_score"] if r["a"]==a else 1-r["paired_score"]
            scores[a].append(s);scores[b].append(1-s)
    scores={a:sum(v)/len(v) for a,v in scores.items()}
    ranked=sorted(candidates,key=lambda a:(-scores[a],a))
    winner=ranked[0]
    tied=[a for a in ranked if scores[a]==scores[winner]]
    if config["backend"]=="erpv":
        weights=Path("erpv_result/erpv-net.json");architecture="ERPV";algorithm=winner.split("-")[0];artifact=f"erpv-g{config['generation']}-model"
    else:
        architecture="MLP-S" if "-MLP-S-" in winner else "MLP-L";algorithm="MINIMAX"
        weights=Path("lab_out")/("eval_small.json" if architecture=="MLP-S" else "eval_deep.json");artifact=f"minimax-g{config['generation']}-models"
    return dict(family=config["family"],generation=config["generation"],agent=winner,algorithm=algorithm,architecture=architecture,training_depth=depth,weights=weights.name,sha256=hashlib.sha256(weights.read_bytes()).hexdigest(),artifact=dict(run_id=os.environ.get("GITHUB_RUN_ID"),name=artifact),selection=dict(protocol=protocol["version"],depth=depth,millis=None,complete=True,mean_score=scores[winner],scores=scores,tied=tied,run_id=os.environ.get("GITHUB_RUN_ID"),commit=os.environ.get("GITHUB_SHA")))
