"""Compare two MLP architectures on the same independent game splits."""
import json
from pathlib import Path
import numpy as np
OUT=Path("lab_out")
meta=json.loads((OUT/"dataset.json").read_text())
tokens=meta["tokens"]; phases=meta["phases"]
zones=["hand","ownDiscard","oppDiscard","pending","source","ownBoard","oppBoard"]
n=len(tokens); index={t:i for i,t in enumerate(tokens)}
scale=np.array(meta['stat_scale'],dtype=np.float32)
assert len(meta["stat_names"])==len(scale)
dim=len(scale)+len(phases)+17*n
def encode(s):
    v=np.zeros(dim,np.float32)
    v[:len(scale)]=np.asarray(s["stats"],np.float32)/scale
    v[len(scale)+phases.index(s["phase"])]=1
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
assert dim == 582 and meta['data_revision']==4 and meta['games_finished']==meta['games_requested']
import time
architectures={"small":[dim,32,1],"deep":[dim,128,64,32,1]}
batch_size=1024
dropout=.10
l2=.0001
learning_rate=.001
max_epochs=16
patience=3
split_names=("train","validation","test")
total=int(meta["positions"])
# Disk-backed float16 features: no multi-gigabyte heap allocation.
X=np.memmap(OUT/"features.bin",mode="w+",dtype=np.float16,shape=(total,dim))
Y=np.empty((total,1),dtype=np.float32)
counts={k:0 for k in split_names}; ids={k:set() for k in split_names}
previous=-1; rows=0
with (OUT/"positions.jsonl").open() as f:
    for line in f:
        r=json.loads(line); s=r["split"]; rank=split_names.index(s)
        assert rank>=previous
        previous=rank
        X[rows]=encode(r["state"]);Y[rows,0]=r["target"]
        ids[s].add(r["game"]);counts[s]+=1;rows+=1
        if rows%200000==0: print("Encoded",rows,flush=True)
X.flush()
assert rows==total and all(counts.values())
assert not (ids["train"]&ids["validation"] or ids["train"]&ids["test"] or ids["validation"]&ids["test"])
a=counts["train"];b=a+counts["validation"]
x,y=X[:a],Y[:a];vx,vy=X[a:b],Y[a:b];tx,ty=X[b:],Y[b:]
print("Dataset",json.dumps(counts), "input shape", X.shape,flush=True)
def metrics(pred,y):
    p=np.clip(pred,1e-6,1-1e-6);mask=y!=.5
    return {"log_loss":float(-np.mean(y*np.log(p)+(1-y)*np.log(1-p))),
            "brier":float(np.mean((pred-y)**2)),
            "accuracy":float(np.mean((pred[mask]>=.5)==(y[mask]>=.5))) if mask.any() else None}
def train(name,architecture):
    rng=np.random.default_rng(42); params=[]; start_time=time.perf_counter()
    for fan_in,fan_out in zip(architecture[:-1],architecture[1:]):
        params.extend([(rng.standard_normal((fan_in,fan_out))*np.sqrt(2/fan_in)).astype(np.float32),
                       np.zeros((1,fan_out),np.float32)])
    def forward(data,p,training=False):
        a=data.astype(np.float32,copy=False)
        activations=[a];relu=[];masks=[]
        for i in range(0,len(p)-2,2):
            z=a@p[i]+p[i+1];a=np.maximum(z,0); mask=None
            if training:
                mask=(rng.random(a.shape,dtype=np.float32)>=dropout).astype(np.float32)/(1-dropout)
                a*=mask
            relu.append(z>0);masks.append(mask);activations.append(a)
        out=1/(1+np.exp(-np.clip(a@p[-2]+p[-1],-30,30)))
        return activations,relu,masks,out
    def predict(data,p):
        return np.concatenate([forward(data[i:i+4096],p)[-1] for i in range(0,len(data),4096)])
    m=[np.zeros_like(p) for p in params];v=[np.zeros_like(p) for p in params]
    best=None;best_loss=float("inf");step=0;history=[];stale=0
    for epoch in range(max_epochs):
        # Shuffle block order and the rows within each block; limits random disk reads.
        blocks=rng.permutation((len(x)+batch_size-1)//batch_size)
        for block in blocks:
            start=int(block)*batch_size
            inds=rng.permutation(np.arange(start,min(start+batch_size,len(x))))
            xb=x[inds];yb=y[inds]
            acts,relu,masks,pred=forward(xb,params,True)
            dz=(pred-yb)/len(xb);grads=[None]*len(params)
            for layer in range(len(architecture)-2,-1,-1):
                k=layer*2
                grads[k]=acts[layer].T@dz+l2*params[k]
                grads[k+1]=dz.sum(axis=0,keepdims=True)
                if layer>0: dz=(dz@params[k].T)*relu[layer-1]*masks[layer-1]
            step+=1
            for i,g in enumerate(grads):
                m[i]=.9*m[i]+.1*g;v[i]=.999*v[i]+.001*g*g
                params[i]-=learning_rate*(m[i]/(1-.9**step))/(np.sqrt(v[i]/(1-.999**step))+1e-8)
        val=metrics(predict(vx,params),vy)
        history.append({"epoch":epoch+1,**val})
        if val["log_loss"]<best_loss:
            best_loss=val["log_loss"];best=[p.copy() for p in params];best_epoch=epoch+1;stale=0
        else: stale+=1
        print(name,"epoch",epoch+1,"validation",val,"best",best_epoch,flush=True)
        if stale>=patience: break
    assert best is not None
    t=time.perf_counter()
    test=metrics(predict(tx,best),ty)
    inference_seconds=time.perf_counter()-t
    report={"architecture":architecture,"best_epoch":best_epoch,"validation":history[best_epoch-1],
            "test":test,"history":history,"parameter_count":sum(a.size for a in best),
            "seconds":time.perf_counter()-start_time,"batched_test_seconds":inference_seconds}
    model={"schema":3,"rules_version":meta["rules_version"],"data_revision":meta["data_revision"],"rotation_id":meta["rotation_id"],
           "rotation_revision":meta["rotation_revision"],"pool":meta["pool"],"tokens":tokens,"phases":phases,
           "zones":zones,"stat_names":meta["stat_names"],"stat_scale":scale.tolist(),
           "architecture":architecture,"weights":[a.tolist() for a in best],"activation":"relu_sigmoid",
           "output":"win_score","seed":42}
    (OUT/f"eval_{name}.json").write_text(json.dumps(model,separators=(",",":")),encoding="utf-8")
    print("MODEL_RESULT",name,json.dumps({k:v for k,v in report.items() if k!="history"}),flush=True)
    return report
reports={name:train(name,arch) for name,arch in architectures.items()}
report={"dataset":meta,"positions_by_split":counts,"models":reports,
        "baseline_constant":metrics(np.full_like(ty,y.mean()),ty),
        "training":{"optimizer":"Adam","learning_rate":learning_rate,"batch_size":batch_size,
                    "dropout":dropout,"l2":l2,"patience":patience,"max_epochs":max_epochs},
        "note":"Test prediction is not playing strength. See tournament.json for paired games."}
(OUT/"metrics.json").write_text(json.dumps(report,indent=2),encoding="utf-8")
print("RESULT",json.dumps({"positions_by_split":counts,"models":{k:{j:v[j] for j in ("architecture","test","best_epoch","parameter_count")} for k,v in reports.items()}}),flush=True)
