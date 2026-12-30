"""Dispatch the training backend declared by a generation."""
import sys,runpy
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from generation import generation
if len(sys.argv)<2: raise SystemExit("Usage: train.py <generation> [--smoke]")
g=generation(sys.argv.pop(1))
if g["backend"]!="erpv": raise SystemExit("Historical model: use original legacy workflow")
runpy.run_path(str(Path(__file__).with_name("erpv.py")),run_name="__main__")
