"""Historical entry point; run from the repository root as before."""
from pathlib import Path
import runpy
runpy.run_path(str(Path(__file__).resolve().parents[1] / "research/benchmarks/quiescence/report.py"), run_name="__main__")
