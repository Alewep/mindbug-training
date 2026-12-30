"""Load a generation configuration without modifying the shared protocol."""
import json,re
from pathlib import Path
def generation(key):
    if not re.fullmatch(r"(minimax|ismcts)/g[1-9][0-9]*",key):
        raise ValueError("Invalid generation")
    return json.loads((Path("lab/generations")/(key+".json")).read_text())
