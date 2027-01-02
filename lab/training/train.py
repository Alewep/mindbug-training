"""Dispatch the training backend declared by a generation."""
import sys,runpy,os
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from generation import generation
if len(sys.argv)<2: raise SystemExit("Usage: train.py <generation> [--smoke]")
g=generation(sys.argv.pop(1))
os.environ["LAB_PROTOCOL"]=g["protocol"]
if g["backend"]=="erpv":
    runpy.run_path(str(Path(__file__).with_name("erpv.py")),run_name="__main__")
elif g["backend"]=="mlp":
    runpy.run_path(str(Path(__file__).parent/"legacy"/"train_mlp.py"),run_name="__main__")
else: raise SystemExit("Historical generation: use archived recipe")
