"""Train joint PointNet/GRU Value + Policy, CPU, streamed by game shard."""
import argparse, gzip, json, math, random, time
from pathlib import Path
import numpy as np
import torch
from torch import nn
import torch.nn.functional as F

ap=argparse.ArgumentParser()
ap.add_argument("--data",default="point_data")
ap.add_argument("--out",default="point_result")
ap.add_argument("--smoke",action="store_true")
args=ap.parse_args()
torch.set_num_threads(2)
torch.manual_seed(42)
random.seed(42)
protocol=json.loads(Path('tool/lab/generations/protocol.json').read_text())
cfg=protocol['data']; search=protocol['generation']
root=Path(args.data)
out=Path(args.out);out.mkdir(exist_ok=True,parents=True)
metas=sorted(root.rglob("meta_*.json"),key=lambda p:int(p.stem.split("_")[-1]))
meta=[json.loads(p.read_text()) for p in metas]
assert len(meta)==(1 if args.smoke else cfg['shards'])
assert [m["shard"] for m in meta]==list(range(len(meta)))
schema_keys=["schema","cards","primitives","tasks","card_features","globals","pool","data_revision","rotation_id","rotation_revision","teacher","depth","iterations","protocol"]
schema={k:meta[0][k] for k in schema_keys}
for m in meta:
    assert all(m[k]==schema[k] for k in schema_keys)
    assert m["smoke"]==args.smoke and m["games"]==(cfg['smoke_games'] if args.smoke else cfg['games_per_shard'])
    assert m["protocol"]==protocol and m["depth"]==search["depth"] and m["iterations"]==search["iterations"]
    assert m["iteration_sum"]==m["searches"]*search["iterations"]
files=[p.parent/("shard_%02d.jsonl.gz"%m["shard"]) for p,m in zip(metas,meta)]
assert all(p.is_file() for p in files)
from collections import Counter
splits=Counter()
for m in meta:splits.update(m["splits"])
total=cfg["smoke_games"] if args.smoke else cfg["games"]
expected=Counter("train" if i<total*2/3 else "validation" if i<total*5/6 else "test" for i in range(total))
assert splits==expected
assert len(schema["cards"])==32 and len(schema["card_features"])==14 and len(schema["globals"])==11
# Resolve known task kinds to elementary operation where appropriate.
# Distinct control flow remains in a separate task embedding, never Policy.
proxy={"allocate":"TOKEN","marmite_token":"TOKEN","hunter":"ATTACK","block":"BLOCK",
       "attackStart":"ATTACK","attackDefend":"ATTACK","discard4":"DISCARD",
       "discard_self":"DISCARD","garden_discard":"DISCARD","discard_control":"DISCARD",
       "sacrifice":"DESTROY","death_token_target":"DESTROY","control_target":"CONTROL",
       "paid_recover":"RECOVER","revive_death":"PLAY","reveal_wipe":"REVEAL",
       "copy_play":"REVEAL","mindbug":"MINDBUG"}
mapping=[0]+[schema["primitives"].index(proxy.get(t,"RESOLVE"))+1 for t in schema["tasks"]]

def collate(rows):
    B=len(rows); states=[r["state"] for r in rows]
    C=max(1,max(len(s["cards"]) for s in states))
    T=max(1,max(len(s["tasks"]) for s in states))
    K=max(len(s["actions"]) for s in states)
    R=max(1,max((len(t["refs"]) for s in states for t in s["tasks"]),default=0))
    D=max(1,max((len(t["defs"]) for s in states for t in s["tasks"]),default=0))
    cards=np.zeros((B,C,15),np.float32); glob=np.zeros((B,11),np.float32)
    tasks=np.zeros((B,T,5),np.float32); refs=np.zeros((B,T,R),np.int64); defs=np.zeros((B,T,D),np.int64)
    atoms=np.zeros((B,K,2,5),np.float32); modes=np.zeros((B,K),np.int64)
    mask=np.zeros((B,K),bool); policy=np.zeros((B,K),np.float32); value=np.zeros(B,np.float32)
    for i,(r,s) in enumerate(zip(rows,states)):
        n=len(s["cards"]);k=len(s["actions"]);glob[i]=s["global"]
        if n: cards[i,:n]=s["cards"]
        for j,t in enumerate(s["tasks"]):
            tasks[i,j]=[t["kind"],t["source"],0,t["actor"],t["n"]]
            refs[i,j,:len(t["refs"])]=t["refs"];defs[i,j,:len(t["defs"])]=t["defs"]
        for j,a in enumerate(s["actions"]):
            assert 1<=len(a["atoms"])<=2 and a["mode"] in (0,1,2)
            atoms[i,j,:len(a["atoms"])]=a["atoms"];modes[i,j]=a["mode"]
        mask[i,:k]=True;policy[i,:k]=r["policy"];value[i]=r["value"]
        assert k>0 and abs(float(policy[i].sum())-1)<1e-5 and (policy[i]>=0).all()
        assert r["value"] in (0,.5,1) and np.isfinite(cards[i]).all()
    return tuple(torch.from_numpy(x) for x in (cards,glob,tasks,refs,defs,atoms,modes,mask,policy,value))

class Model(nn.Module):
    def __init__(self):
        super().__init__()
        self.card_id=nn.Embedding(len(schema["cards"])+1,16,padding_idx=0)
        self.point=nn.Linear(30,32)
        self.primitive=nn.Embedding(len(schema["primitives"])+1,8,padding_idx=0)
        self.atom=nn.Linear(74,32)
        self.task_id=nn.Embedding(len(schema["tasks"])+1,8,padding_idx=0)
        self.task=nn.Linear(32+8+32+16,32)
        self.pile=nn.GRU(32,16,batch_first=True)
        self.sequence=nn.GRU(32,32,batch_first=True)
        self.context=nn.Linear(91,64)
        self.value=nn.Sequential(nn.Linear(64,32),nn.ReLU(),nn.Linear(32,1))
        self.policy=nn.Sequential(nn.Linear(96,32),nn.ReLU(),nn.Linear(32,1))
        self.register_buffer("mapping",torch.tensor(mapping,dtype=torch.long))
    @staticmethod
    def gather(table,ids):
        return table[torch.arange(table.size(0)).view(-1,*([1]*(ids.ndim-1))),ids.long()]
    def atom_encode(self,table,x,kind=None):
        k=x[...,0].long() if kind is None else kind
        h=torch.cat((self.primitive(k),self.gather(table,x[...,1]),self.gather(table,x[...,2]),x[...,3:5]),-1)
        return F.relu(self.atom(h))*(k!=0).unsqueeze(-1)
    def forward(self,cards,glob,tasks,refs,defs,atoms,modes,mask):
        B=cards.size(0); valid=cards[...,0]!=0
        points=F.relu(self.point(torch.cat((self.card_id(cards[...,0].long()),cards[...,1:]),-1)))*valid.unsqueeze(-1)
        table=torch.cat((points.new_zeros(B,1,32),points),1)
        pool=torch.cat((points.amax(1),points.sum(1)),-1)
        tk=tasks[...,0].long(); tm=tk!=0
        task_atom=self.atom_encode(table,tasks,self.mapping[tk])
        tr=self.gather(table,refs).sum(-2)
        td=self.card_id(defs).sum(-2)
        t=F.relu(self.task(torch.cat((task_atom,self.task_id(tk),tr,td),-1)))*tm.unsqueeze(-1)
        hs,_=self.pile(t)
        count=tm.sum(1)
        pile=hs[torch.arange(B),(count-1).clamp(min=0)]*(count>0).unsqueeze(-1)
        ctx=F.relu(self.context(torch.cat((pool,pile,glob),-1)))
        v=self.value(ctx).squeeze(-1)
        a=self.atom_encode(table,atoms)
        # One/two atoms; sequence is order sensitive, set is invariant.
        seq,_=self.sequence(a.reshape(-1,2,32))
        ac=(atoms[...,0]!=0).sum(-1)
        seq=seq[torch.arange(seq.size(0)),(ac.reshape(-1)-1).clamp(min=0)].reshape(B,-1,32)
        ae=torch.where((modes==1).unsqueeze(-1),seq,torch.where((modes==2).unsqueeze(-1),a.sum(-2),a[:,:,0]))
        logits=self.policy(torch.cat((ctx[:,None,:].expand(-1,ae.size(1),-1),ae),-1)).squeeze(-1)
        return v,logits.masked_fill(~mask,-1e9)

def batches(split,epoch=0):
    order=list(range(len(files)))
    if split=="train":random.Random(42+epoch).shuffle(order)
    for i in order:
        if split not in meta[i]["splits"]:continue
        buf=[]; rows=0; games=set()
        with gzip.open(files[i],"rt") as f:
            for line in f:
                r=json.loads(line)
                assert r["game"]//cfg["games_per_shard"]==meta[i]["shard"]
                rows+=1;games.add(r["game"])
                total=cfg["smoke_games"] if args.smoke else cfg["games"]
                expected="train" if r["game"]<total*2/3 else "validation" if r["game"]<total*5/6 else "test"
                assert r["split"]==expected
                if r["split"]!=split:continue
                buf.append(r)
                if len(buf)>=256:
                    if split=="train":random.Random(42+epoch*100000+i*1000+rows).shuffle(buf)
                    yield collate(buf);buf=[]
            if buf:yield collate(buf)
        assert rows==meta[i]["rows"] and len(games)==meta[i]["games"]

def run(model,split,optimizer=None,epoch=0):
    training=optimizer is not None
    model.train(training)
    totals=np.zeros(8,np.float64)
    start=time.monotonic()
    with torch.set_grad_enabled(training):
        for batch in batches(split,epoch):
            v,z=model(*batch[:8]);mask,pi,y=batch[-3:]
            multi=mask.sum(-1)>1
            lv=F.binary_cross_entropy_with_logits(v,y,reduction="none")
            lp=-(pi*F.log_softmax(z,-1)).sum(-1)
            loss=lv.mean()+(lp[multi].mean() if multi.any() else lp.sum()*0)
            if training:
                optimizer.zero_grad();loss.backward();nn.utils.clip_grad_norm_(model.parameters(),5);optimizer.step()
            pred=v.sigmoid();guess=z.argmax(-1);best=pi.argmax(-1)
            non_draw=y!=.5
            totals+=np.array([len(y),lv.sum().item(),((pred-y)**2).sum().item(),((pred>=.5)==(y>=.5))[non_draw].sum().item(),non_draw.sum().item(),multi.sum().item(),lp[multi].sum().item(),(guess[multi]==best[multi]).sum().item()])
    n,l,b,c,nd,m,pl,pc=totals
    assert n>0 and m>0 and nd>0
    return dict(rows=int(n),value_log_loss=l/n,value_brier=b/n,value_accuracy=c/nd,policy_rows=int(m),policy_cross_entropy=pl/m,policy_top1=pc/m,seconds=time.monotonic()-start)

model=Model()
opt=torch.optim.AdamW(model.parameters(),lr=.001,weight_decay=.0001)
best=None; best_score=float("inf");history=[];stale=0
for epoch in range(1,2 if args.smoke else 13):
    tr=run(model,"train",opt,epoch);va=run(model,"validation")
    score=va["value_log_loss"]+va["policy_cross_entropy"]
    history.append(dict(epoch=epoch,train=tr,validation=va))
    print("EPOCH",json.dumps(history[-1]),flush=True)
    if score<best_score:
        best_score=score;best={k:v.detach().clone() for k,v in model.state_dict().items()};best_epoch=epoch;stale=0
    else:stale+=1
    if stale>=3:break
assert best is not None
model.load_state_dict(best);test=run(model,"test")
report=dict(schema=schema,games=sum(m["games"] for m in meta),rows=sum(m["rows"] for m in meta),smoke=args.smoke,parameters=sum(p.numel() for p in model.parameters()),best_epoch=best_epoch,history=history,test=test)
(out/"metrics.json").write_text(json.dumps(report,indent=2))
# Row-major PyTorch Linear weights [out,in]; GRU gates reset, update, new.
export=dict(schema=schema,architecture=dict(card_embedding=16,point=32,action=32,pile=16,context=64),weights={k:v.tolist() for k,v in best.items()})
(out/"point-policy-value.json").write_text(json.dumps(export,separators=(",",":")))
# Export parity examples from independent test split for Dart runtime validation.
samples=[]
for i,path in enumerate(files):
    if "test" not in meta[i]["splits"]:continue
    with gzip.open(path,"rt") as f:
        for line in f:
            r=json.loads(line)
            if r["split"]!="test":continue
            if len(samples)>=32:break
            batch=collate([r])
            with torch.no_grad():v,z=model(*batch[:8])
            samples.append(dict(state=r["state"],value=v.sigmoid().item(),policy=z.softmax(-1)[0].tolist()))
    if len(samples)>=32:break
(out/"parity.json").write_text(json.dumps(samples,separators=(",",":")))
print("RESULT",json.dumps({k:v for k,v in report.items() if k!="history"}),flush=True)
