#!/usr/bin/env python3

"""
Export + visualise the GLOBAL Swiss-Prot knowledge graph.

Rebuilds the same graph as step7_build_global_knowledge_graph.py
(UniProt protein --HAS_GO_TERM--> GO term) without needing networkx,
then writes:

    nodes.json / edges.json   same schema as step7 (+ GO name/namespace)
    nodes.csv  / edges.csv    ready to import into Gephi / Cytoscape
    global_kg_visualization.html
        - GO overview : top GO terms, linked by number of shared proteins
        - Sample      : random proteins with all their GO terms (real edges)

Run from this folder:
    python3 export_global_kg.py [path/to/swissprot_full.tsv]
"""

import collections
import csv
import itertools
import json
import os
import random
import sys

INPUT_FILE = sys.argv[1] if len(sys.argv) > 1 else "../Server_files/Peptide_llm/Step 1 - Data Download/swissprot_full.tsv"
OBO_FILE = "go-basic.obo"

TOP_GO_TERMS = 150       # nodes in the GO overview
TOP_GO_LINKS = 700       # strongest co-annotation links kept
SAMPLE_PROTEINS = 150    # proteins in the sample view
SEED = 7

NAMESPACE_SHORT = {
    "biological_process": "BP",
    "molecular_function": "MF",
    "cellular_component": "CC",
}


def load_go_names(path):
    names = {}
    if not os.path.exists(path):
        print(f"WARNING: {path} not found - GO names will be blank")
        return names
    cur = None
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.rstrip("\n")
            if line == "[Term]":
                cur = {}
            elif line.startswith("[") and line.endswith("]"):
                cur = None
            elif cur is not None and line.startswith("id: "):
                cur["id"] = line[4:]
                names[cur["id"]] = cur
            elif cur is not None and line.startswith("name: "):
                cur["name"] = line[6:]
            elif cur is not None and line.startswith("namespace: "):
                cur["ns"] = NAMESPACE_SHORT.get(line[11:], "")
            elif cur is not None and line.startswith("alt_id: "):
                names[line[8:]] = cur
    return names


def clean_go_id(go_id):
    return go_id.strip().strip('"').strip("'")


def main():
    csv.field_size_limit(10 ** 9)
    go_info = load_go_names(OBO_FILE)

    # ------------------------------------------------------------------
    # Build graph (same rules as step7)
    # ------------------------------------------------------------------
    print(f"Reading {INPUT_FILE} ...")
    proteins = {}                 # entry -> sequence_length (insertion order)
    protein_go = {}               # entry -> sorted GO ids
    go_degree = collections.Counter()

    with open(INPUT_FILE, encoding="utf-8", errors="replace", newline="") as f:
        for row in csv.DictReader(f, delimiter="\t"):
            entry = (row.get("Entry") or "").strip()
            if not entry:
                continue
            proteins[entry] = len((row.get("Sequence") or "").strip())
            go_ids = sorted({
                x for x in (clean_go_id(g) for g in
                            (row.get("Gene Ontology IDs") or "").split(";"))
                if x.startswith("GO:")
            })
            if go_ids:
                protein_go[entry] = go_ids
                go_degree.update(go_ids)

    n_edges = sum(len(v) for v in protein_go.values())
    print(f"Proteins : {len(proteins):,}")
    print(f"GO terms : {len(go_degree):,}")
    print(f"Edges    : {n_edges:,}")

    def go_attrs(go_id):
        info = go_info.get(go_id, {})
        return info.get("name", ""), info.get("ns", "")

    # ------------------------------------------------------------------
    # nodes / edges  (JSON + CSV)
    # ------------------------------------------------------------------
    print("Writing nodes.json / nodes.csv ...")
    go_order = list(dict.fromkeys(g for gs in protein_go.values() for g in gs))
    with open("nodes.json", "w", encoding="utf-8") as fj, \
            open("nodes.csv", "w", encoding="utf-8", newline="") as fc:
        w = csv.writer(fc)
        w.writerow(["Id", "Label", "node_type", "sequence_length",
                    "go_name", "go_namespace", "degree"])
        fj.write("[\n")
        first = True
        for entry, length in proteins.items():
            rec = {"id": entry, "node_type": "protein",
                   "sequence_length": length}
            fj.write(("" if first else ",\n") + json.dumps(rec))
            first = False
            w.writerow([entry, entry, "protein", length, "", "",
                        len(protein_go.get(entry, ()))])
        for go_id in go_order:
            name, ns = go_attrs(go_id)
            rec = {"id": go_id, "node_type": "go_term",
                   "sequence_length": None,
                   "go_name": name, "go_namespace": ns}
            fj.write(",\n" + json.dumps(rec))
            w.writerow([go_id, name or go_id, "go_term", "", name, ns,
                        go_degree[go_id]])
        fj.write("\n]\n")

    print("Writing edges.json / edges.csv ...")
    with open("edges.json", "w", encoding="utf-8") as fj, \
            open("edges.csv", "w", encoding="utf-8", newline="") as fc:
        w = csv.writer(fc)
        w.writerow(["Source", "Target", "Type", "relation", "source_database"])
        fj.write("[\n")
        first = True
        for entry, go_ids in protein_go.items():
            for go_id in go_ids:
                rec = {"source": entry, "target": go_id,
                       "relation": "HAS_GO_TERM",
                       "source_database": "swissprot_full.tsv"}
                fj.write(("" if first else ",\n") + json.dumps(rec))
                first = False
                w.writerow([entry, go_id, "Directed", "HAS_GO_TERM",
                            "swissprot_full.tsv"])
        fj.write("\n]\n")

    # ------------------------------------------------------------------
    # View 1: GO overview (co-annotation network of top GO terms)
    # ------------------------------------------------------------------
    print("Building GO overview ...")
    top = [g for g, _ in go_degree.most_common(TOP_GO_TERMS)]
    top_set = set(top)
    pair_count = collections.Counter()
    for go_ids in protein_go.values():
        hits = [g for g in go_ids if g in top_set]
        pair_count.update(itertools.combinations(hits, 2))

    # rank links by Jaccard so hub terms don't swallow everything
    def jaccard(pair, shared):
        a, b = pair
        return shared / (go_degree[a] + go_degree[b] - shared)

    links = sorted(pair_count.items(),
                   key=lambda kv: jaccard(*kv), reverse=True)[:TOP_GO_LINKS]
    overview = {
        "nodes": [{"id": g, "name": go_attrs(g)[0], "ns": go_attrs(g)[1],
                   "deg": go_degree[g]} for g in top],
        "edges": [{"s": a, "t": b, "w": c,
                   "j": round(jaccard((a, b), c), 3)}
                  for (a, b), c in links],
    }

    # ------------------------------------------------------------------
    # View 2: random protein sample with its real GO edges
    # ------------------------------------------------------------------
    print("Building sample subgraph ...")
    rng = random.Random(SEED)
    annotated = [p for p, gs in protein_go.items() if len(gs) <= 25]
    sample = rng.sample(annotated, SAMPLE_PROTEINS)
    sample_go = sorted({g for p in sample for g in protein_go[p]})
    sample_view = {
        "nodes": [{"id": p, "type": "protein", "len": proteins[p]}
                  for p in sample] +
                 [{"id": g, "type": "go_term", "name": go_attrs(g)[0],
                   "ns": go_attrs(g)[1], "deg": go_degree[g]}
                  for g in sample_go],
        "edges": [{"s": p, "t": g} for p in sample for g in protein_go[p]],
    }

    stats = {
        "proteins": len(proteins),
        "proteins_with_go": len(protein_go),
        "go_terms": len(go_degree),
        "edges": n_edges,
    }

    with open("viz_template.html", encoding="utf-8") as f:
        html = f.read()
    html = html.replace("/*__DATA__*/", "const DATA = " + json.dumps({
        "stats": stats, "overview": overview, "sample": sample_view,
    }) + ";")
    with open("global_kg_visualization.html", "w", encoding="utf-8") as f:
        f.write(html)

    print("Done:")
    for fn in ("nodes.json", "edges.json", "nodes.csv", "edges.csv",
               "global_kg_visualization.html"):
        print(f"  {fn:32s} {os.path.getsize(fn) / 1e6:8.1f} MB")


if __name__ == "__main__":
    main()
