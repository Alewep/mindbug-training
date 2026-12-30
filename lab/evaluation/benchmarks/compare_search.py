import json
import statistics
import sys
from pathlib import Path

old,new=[json.loads(Path(p).read_text()) for p in sys.argv[1:]]
assert old["positions"]==new["positions"]
report={"positions":new["positions"],"budget_ms":2000,"models":{}}
for name in old["models"]:
    a,b=old["models"][name],new["models"][name]
    assert abs(a["checksum"]-b["checksum"])<1e-6
    result={"eval_us_before":a["eval_us"],"eval_us_after":b["eval_us"],
            "eval_speedup":a["eval_us"]/b["eval_us"],"depths":{}}
    for depth in (4,5):
        aa=[r for r in a["runs"] if r["requested"]==depth]
        bb=[r for r in b["runs"] if r["requested"]==depth]
        assert [r["position"] for r in aa]==[r["position"] for r in bb]
        comparable=[(x,y) for x,y in zip(aa,bb) if x["completed"]==y["completed"]==depth]
        assert all(abs(x["score"]-y["score"])<1e-8 for x,y in comparable), "Search value mismatch"
        def stats(rows):
            return {"completed":sum(r["completed"]==depth for r in rows),"total":len(rows),
                    "median_ms":statistics.median(r["ms"] for r in rows),
                    "mean_depth":statistics.mean(r["completed"] for r in rows)}
        result["depths"][str(depth)]={"before":stats(aa),"after":stats(bb),
            "both_completed":len(comparable),
            "paired_speedup":statistics.median(x["ms"]/max(y["ms"],.001) for x,y in comparable) if comparable else None,
            "paired_nodes_before":sum(x["nodes"] for x,y in comparable),
            "paired_nodes_after":sum(y["nodes"] for x,y in comparable)}
    report["models"][name]=result
print("BENCHMARK_RESULT",json.dumps(report))
Path("benchmark_report.json").write_text(json.dumps(report,indent=2))
