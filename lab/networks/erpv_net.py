"""ERPV-Net: entity/relational encoders, sequential context, joint policy/value."""
import torch
from torch import nn
import torch.nn.functional as F

# Resolve known task kinds to elementary operation where appropriate.
# Distinct control flow remains in a separate task embedding, never Policy.
proxy={"allocate":"TOKEN","marmite_token":"TOKEN","hunter":"ATTACK","block":"BLOCK",
       "attackStart":"ATTACK","attackDefend":"ATTACK","discard4":"DISCARD",
       "discard_self":"DISCARD","garden_discard":"DISCARD","discard_control":"DISCARD",
       "sacrifice":"DESTROY","death_token_target":"DESTROY","control_target":"CONTROL",
       "paid_recover":"RECOVER","revive_death":"PLAY","reveal_wipe":"REVEAL",
       "copy_play":"REVEAL","mindbug":"MINDBUG"}
def task_mapping(schema):
    return [0]+[schema["primitives"].index(proxy.get(t,"RESOLVE"))+1 for t in schema["tasks"]]

class ErpvNet(nn.Module):
    def __init__(self,schema):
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
        self.register_buffer("mapping",torch.tensor(task_mapping(schema),dtype=torch.long))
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

