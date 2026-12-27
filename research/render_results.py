"""Generate the French research dashboard from registry and archived JSON, never from chat summaries."""
import json
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
REPO="https://github.com/Alewep/mindbug-training"
def load(path): return json.loads(path.read_text())
def pct(v): return f"{100*v:.2f} %".replace(".",",")
def dec(v): return f"{v:.4f}".replace(".",",")
def num(v): return f"{v:,}".replace(","," ")
def artifact_link(e): return f"[Source]({REPO}/actions/runs/{e['run']}/artifacts/{e['artifact']['id']})"
def local_link(path,label):
    return f"[{label}]({path.removeprefix('research/')})"
r=load(ROOT/"research/registry.json")
experiments={e["id"]:e for e in r["experiments"]}
state={"completed":"Terminé","queued":"En file (instantané)","in_progress":"En cours (instantané)","planned":"Prévu","failed":"Échec"}
lines=["# Laboratoire IA — résultats et provenance","",
       "> Généré par `python3 research/render_results.py`. Ne pas modifier les chiffres à la main.",
       "", "Rotation observée V4 (32 cartes / 46 exemplaires) ; résultats internes, non Elo officiel. Les temps sont mesurés sur serveur.","",
       "## Générations indépendantes","",
       "| Modèle | Professeur | Recherche d'entraînement | Parties | Positions | Exactitude test | Log-loss | État |",
       "|---|---|---|---:|---:|---:|---:|---|"]
for g in r["generations"]:
    folder=ROOT/g["folder"]
    exp=experiments[g["experiment"]]
    report=None
    for p in (folder/"metrics.json",folder/"generation2-report.json"):
        if p.exists():
            report=load(p)
            break
    if report is None and g["family"]=="minimax":
        p=ROOT/"assets/models"/("metrics.json" if g["generation"]==1 else "generation2-report.json")
        report=load(p) if p.exists() else None
    for w,key in zip(g["weights"],["small","deep"]):
        metric=report["models"][key]["test"] if report else {}
        ds=report["dataset"] if report else {}
        values=[w["id"],g["teacher"],g["search"]+f" P{g['depth']}"+("+Q" if g["quiescence"] else ""),
                num(ds["games_finished"]) if ds else "—",num(ds["positions"]) if ds else "—",
                pct(metric["accuracy"]) if metric else "—",dec(metric["log_loss"]) if metric else "—",
                ("Embarqué" if g["status"]=="embedded" else "Expérimental")]
        values[0]=local_link(g["folder"]+"/config.json",w["id"])
        lines.append("| "+" | ".join(values)+" |")
lines+=["","Les exactitudes sont mesurées sur les jeux de test propres à chaque génération : elles ne suffisent pas à comparer leur force de jeu.","",
        "## Registre des expériences","","| ID | Expérience | Volume | État | Rapport / source |","|---|---|---|---|---|"]
for e in r["experiments"]:
    volume=e.get("scope") or (num(e["games"])+" parties" if "games" in e else num(e["games_planned"])+" prévues" if "games_planned" in e else "—")
    links=[]
    if e.get("folder") and (ROOT/e["folder"]/"provenance.json").exists():
        links.append(local_link(e["folder"]+"/provenance.json","Archive + SHA-256"))
    if e.get("artifact"): links.append(artifact_link(e))
    elif e.get("run"): links.append(f"[Exécution]({REPO}/actions/runs/{e['run']})")
    lines.append("| "+" | ".join([e["id"],e["title"],volume,state.get(e["status"],e["status"])," · ".join(links) or "—"])+" |")
lines+=["","## Conclusions et limites des protocoles",""]
for e in r["experiments"]:
    lines.append(f"- **{e['id']} :** {e['note']}")
p=ROOT/"research/experiments/EXP-006/ismcts-leaf-report.json"
if p.exists():
    lines+=["","### ISMCTS sans rollout face à Minimax, réseau G2-S commun","",
            "| Protocole | Victoires ISMCTS | Score ISMCTS | IC 95 % | Elo relatif |",
            "|---|---:|---:|---|---:|"]
    for row in load(p)["summary"]:
        lines.append(f"| {row['protocol']} | {row['wins']}/{row['games']} | {pct(row['score'])} | {pct(row['ci95'][0])} à {pct(row['ci95'][1])} | {row['elo']:.1f} |")
    lines+=["","Le résultat concerne IS-v2 avec G2-S et Q, pas la force de la lignée ISMCTS-G1."]
lines+=["","## Comparabilité","",
        "- Comparer les Elo seulement au sein d'un même protocole et d'une même échelle.",
        "- Conserver les parties incomplètes, limites de profondeur, temps réellement mesurés et intervalles de confiance.",
        "- Les rapports archivés et leurs empreintes sont la source de vérité ; un succès CI n'établit pas à lui seul un résultat scientifique.",
        "- Les historiques détaillés antérieurs restent dans [RESULTS.md](../RESULTS.md).",""]
(ROOT/"research/RESULTS.md").write_text("\n".join(lines),encoding="utf-8")
print("Generated research/RESULTS.md")
