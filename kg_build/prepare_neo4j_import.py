#!/usr/bin/env python3
"""Convert nodes.csv / edges.csv into neo4j-admin bulk-import CSVs (../neo4j_docker/import/)."""
import csv, os

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "neo4j_docker", "import")
os.makedirs(OUT, exist_ok=True)

with open("nodes.csv", encoding="utf-8", newline="") as f, \
        open(f"{OUT}/proteins.csv", "w", encoding="utf-8", newline="") as fp, \
        open(f"{OUT}/go_terms.csv", "w", encoding="utf-8", newline="") as fg:
    wp, wg = csv.writer(fp), csv.writer(fg)
    wp.writerow(["uniprot_id:ID", "sequence_length:int", "go_count:int", ":LABEL"])
    wg.writerow(["go_id:ID", "name", "namespace", "protein_count:int", ":LABEL"])
    for r in csv.DictReader(f):
        if r["node_type"] == "protein":
            wp.writerow([r["Id"], r["sequence_length"], r["degree"], "Protein"])
        else:
            wg.writerow([r["Id"], r["go_name"], r["go_namespace"], r["degree"], "GOTerm"])

with open("edges.csv", encoding="utf-8", newline="") as f, \
        open(f"{OUT}/has_go_term.csv", "w", encoding="utf-8", newline="") as fe:
    w = csv.writer(fe)
    w.writerow([":START_ID", ":END_ID", ":TYPE", "source_database"])
    for r in csv.DictReader(f):
        w.writerow([r["Source"], r["Target"], r["relation"], r["source_database"]])
print("done")
