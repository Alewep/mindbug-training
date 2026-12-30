"""Historical MLP forward pass and prediction; same weights and arithmetic."""
import numpy as np

def forward(data,p,training=False,*,rng=None,dropout=.10):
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
