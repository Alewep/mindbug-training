"""Small CPU-only value model: categorical tokens plus raw observation statistics."""
import json
from pathlib import Path
import numpy as np
OUT=Path("lab_out")
meta=json.loads((OUT/"dataset.json").read_text())
tokens=meta["tokens"]; phases=meta["phases"]
zones=["hand","ownDiscard","oppDiscard","pending","source","ownBoard","oppBoard"]
n=len(tokens); index={t:i for i,t in enumerate(tokens)}
scale=np.array([3,2,5,5,5,10,3,2,5,5,5,10,1,1,20,3,30,45],dtype=np.float32)
assert len(meta["stat_names"])==len(scale)
dim=len(scale)+len(phases)+17*n
def encode(s):
    v=np.zeros(dim,np.float32)
    v[:len(scale)]=np.asarray(s["stats"],np.float32)/scale
    if s["phase"] in phases: v[len(scale)+phases.index(s["phase"])]=1
    off=len(scale)+len(phases)
    for z in zones[:5]:
        vals=s[z] if z not in ("pending","source") else ([] if s[z] is None else [s[z]])
        for t in vals: v[off+index[t]]+=1
        off+=n
    for z in zones[5:]:
        for t,power,octonite,spent,suppressed,temp in s[z]:
            k=off+index[t]*6
            v[k:k+6]+=np.array([1,power/10,octonite/3,spent,suppressed,temp],np.float32)
        off+=6*n
    return v
groups={k:[] for k in ("train","validation","test")}
ids={k:set() for k in groups}
with (OUT/"positions.jsonl").open() as f:
    for line in f:
        r=json.loads(line); groups[r["split"]].append((encode(r["state"]),r["target"]));ids[r["split"]].add(r["game"])
assert not (ids["train"]&ids["validation"] or ids["train"]&ids["test"] or ids["validation"]&ids["test"])
assert all(groups.values())
def dataset(k):
    x,y=zip(*groups[k]);return np.stack(x),np.asarray(y,np.float32).reshape(-1,1)
x,y=dataset("train");vx,vy=dataset("validation");tx,ty=dataset("test")
rng=np.random.default_rng(42)
params=[(rng.standard_normal((dim,32))*np.sqrt(2/dim)).astype(np.float32),np.zeros((1,32),np.float32),
        (rng.standard_normal((32,1))*.15).astype(np.float32),np.zeros((1,1),np.float32)]
def forward(x,p):
    h=np.maximum(x@p[0]+p[1],0)
    return h,1/(1+np.exp(-np.clip(h@p[2]+p[3],-30,30)))
def metrics(pred,y):
    p=np.clip(pred,1e-6,1-1e-6);mask=y!=.5
    return {"log_loss":float(-np.mean(y*np.log(p)+(1-y)*np.log(1-p))),
            "brier":float(np.mean((pred-y)**2)),
            "accuracy":float(np.mean((pred[mask]>=.5)==(y[mask]>=.5))) if mask.any() else None}
m=[np.zeros_like(p) for p in params];v=[np.zeros_like(p) for p in params]
best=None;best_loss=float("inf");step=0;history=[]
for epoch in range(24):
    order=rng.permutation(len(x))
    for start in range(0,len(x),256):
        inds=order[start:start+256];xb=x[inds];yb=y[inds]
        h,pred=forward(xb,params);dz=(pred-yb)/len(xb);dh=(dz@params[2].T)*(h>0)
        grads=[xb.T@dh,dh.sum(axis=0,keepdims=True),h.T@dz,dz.sum(axis=0,keepdims=True)]
        step+=1
        for i,g in enumerate(grads):
            m[i]=.9*m[i]+.1*g;v[i]=.999*v[i]+.001*g*g
            params[i]-=.001*(m[i]/(1-.9**step))/(np.sqrt(v[i]/(1-.999**step))+1e-8)
    val=metrics(forward(vx,params)[1],vy);history.append({"epoch":epoch+1,**val})
    if val["log_loss"]<best_loss:
        best_loss=val["log_loss"];best=[p.copy() for p in params];best_epoch=epoch+1
    print(f"epoch={epoch+1} validation={val}",flush=True)
assert best is not None
report={"dataset":meta,"positions_by_split":{k:len(v) for k,v in groups.items()},
        "best_epoch":best_epoch,"validation":history[best_epoch-1],
        "test":metrics(forward(tx,best)[1],ty),"baseline_constant":metrics(np.full_like(ty,y.mean()),ty),
        "history":history,"parameter_count":sum(a.size for a in best),
        "note":"Outcome prediction on experimental engine; not a playing-strength benchmark."}
model={"schema":1,"data_revision":meta["data_revision"],"rotation_id":meta["rotation_id"],
       "rotation_revision":meta["rotation_revision"],"pool":meta["pool"],"tokens":tokens,"phases":phases,
       "zones":zones,"stat_names":meta["stat_names"],"stat_scale":scale.tolist(),
       "architecture":[dim,32,1],"weights":[a.tolist() for a in best],"activation":"relu_sigmoid","output":"win_score","seed":42}
(OUT/"eval_model.json").write_text(json.dumps(model,separators=(",",":")),encoding="utf-8")
(OUT/"metrics.json").write_text(json.dumps(report,indent=2),encoding="utf-8")
print("RESULT",json.dumps({k:report[k] for k in ["positions_by_split","best_epoch","test","baseline_constant","parameter_count"]}),flush=True)
