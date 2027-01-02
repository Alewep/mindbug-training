"""Load a generation configuration without modifying the shared protocol."""
import json,re
from pathlib import Path
def generation(key):
    if not re.fullmatch(r"(minimax|ismcts)/g[1-9][0-9]*",key):
        raise ValueError("Invalid generation")
    return json.loads((Path("lab/generations")/(key+".json")).read_text())

def protocol_for(g):
    version=g["protocol"]
    assert version in ("lab-v2","lab-v3")
    return json.loads(Path("lab/protocol-v3.json" if version=="lab-v3" else "lab/protocol.json").read_text())
def teacher_path(g):
    return g.get("teacher_weights_path",g["teacher"]["weights"])
