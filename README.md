# Global protein–GO knowledge graph

A knowledge graph of the whole of Swiss-Prot, linking every reviewed UniProt protein to its Gene Ontology annotations. It's the knowledge-graph stage of a peptide RAG pipeline: FAISS retrieves the nearest proteins to a new peptide, and this graph turns those neighbours into GO-term predictions.

| | Count |
|---|---|
| `Protein` nodes | 575,503 (555,469 with at least one GO term) |
| `GOTerm` nodes | 28,507 (BP 17,435 · MF 8,209 · CC 2,863) |
| `HAS_GO_TERM` relationships | 3,372,648 |

```
(:Protein {uniprot_id, sequence_length, go_count})
    -[:HAS_GO_TERM {source_database}]->
(:GOTerm {go_id, name, namespace, protein_count})
```

Three optional layers extend it:

- **GO hierarchy** (`add_go_hierarchy.py`): `(:GOTerm)-[:IS_A|PART_OF]->(:GOTerm)`, the parent links of `go-basic.obo` (46,313 is_a, 5,027 part_of), plus 2,620 broader terms that no protein is annotated with directly, so every term reaches its root. 402 annotated terms are obsolete in the GO release used; the 218 with a single replacement get `(:GOTerm)-[:REPLACED_BY]->(:GOTerm)`. Each term gets `propagated_count`, the proteins annotated with it or a more specific term. Each term also gets its `definition` from go-basic.obo. Support can then be counted the CAFA way: a protein annotated with "defense response to Gram-positive bacterium" also has "defense response to bacterium" and every term above it.
- **Literature** (`add_literature.py`): `(:Paper {pmid})-[:SUPPORTS {uniprot_id, evidence}]->(:GOTerm)`, the PubMed papers each protein's GO annotation rests on, from UniProt's GO evidence. 159,903 papers and 606,364 links, backing 527,566 of the protein–GO pairs. Literature can then be retrieved per GO term instead of per protein.
- **KEGG** (`add_kegg.py`, **local use only**): `(:Protein)-[:IN_ORTHOLOG]->(:KO)-[:IN_PATHWAY]->(:Pathway)-[:ASSOCIATED_WITH {shared, jaccard}]->(:GOTerm)`, KEGG Orthology groups and reference pathways, plus each pathway's most shared GO terms. 24,195 KOs and 503 pathways. KEGG data may not be redistributed, so its output (`kegg_import/`) is ignored by git and never published; only the script is.
- **Predicted KOs** (`add_kofam_predictions.py`, **local use only**): KEGG reaches a protein only through a KEGG gene, so 151,203 proteins had no KO. KofamScan (HMMER against KEGG's KOfam profiles, Step 7d) assigned one to 63,213 of them: 67,201 `IN_ORTHOLOG {source: 'kofam', score, threshold, f_measure, low_confidence}` links, 798 KOs new to the graph and 929 KO → pathway links. `low_confidence` marks the 5,337 links whose KO profile has an F-measure below 0.7: on 10,000 proteins with known KEGG KOs, 99.4% of assignments with F ≥ 0.9 matched KEGG, 92.9% with 0.7–0.9 and 59.1% below 0.7. KEGG's own links carry no `source`. KO and Pathway nodes count both kinds (`protein_count`), with `predicted_count` and `low_confidence_count` for the predicted share; `ASSOCIATED_WITH` stays computed from KEGG's links only.

## Repository layout

```
export_global_kg.py       graph export without NetworkX (nodes/edges JSON+CSV) + visualisation HTML
prepare_neo4j_import.py   nodes/edges CSV -> neo4j-admin import CSVs (neo4j_import/)
add_literature.py         Paper nodes + SUPPORTS edges (neo4j_import/papers.csv, supports.csv)
add_go_hierarchy.py       GO term parent links + ancestor terms + propagated counts (neo4j_import/go_*.csv)
add_kegg.py               KO + Pathway nodes and their edges (kegg_import/, local use only)
add_kofam_predictions.py  KofamScan-predicted Protein -> KO links, flagged by confidence (kegg_import/kofam_*.csv)
setup_neo4j.sh            fresh Neo4j import of neo4j_import/ (+ literature, GO hierarchy, KEGG when present)
load_literature.cypher    add the literature to a running Neo4j
load_go_hierarchy.cypher  add the GO hierarchy to a running Neo4j
load_kegg.cypher          add KEGG to a running Neo4j
load_kofam_predictions.cypher  add the predicted KOs to a running Neo4j that has KEGG
pipeline/                 step7 builds the graph with NetworkX (GraphML), step8 queries it for FAISS hits
neo4j_docker/             run the graph in Neo4j via Docker (Windows .bat launchers + neo4j.sh)
queries/                  exploration Cypher queries
```

Generated data sits next to the scripts and is not in git: `nodes.*`, `edges.*`, `go-basic.obo`, `neo4j_import/`, `kegg_import/`, and `neo4j_docker/{import,backups,images}`.

## Quick start: load the ready-made database

1. Download `neo4j-global-kg.dump` from this repo's **Releases** page and put it in `neo4j_docker/backups/`.
2. Start Neo4j and load the dump:
   ```bash
   cd neo4j_docker
   ./neo4j.sh start      # or double-click 1_start.bat on Windows (runs through WSL)
   ./neo4j.sh restore    # loads the newest .dump in backups/
   ```
3. Open http://localhost:7474 and log in as `neo4j` / `kgpassword123`.

The only requirement is Docker (in WSL or on Linux). See `neo4j_docker/README.txt` for every command.

## Build from scratch

You need `swissprot_full.tsv`, a UniProt export with the columns `Entry`, `Sequence` and `Gene Ontology IDs`.

```bash
curl -LO https://purl.obolibrary.org/obo/go/go-basic.obo      # GO term names
python3 export_global_kg.py path/to/swissprot_full.tsv         # nodes/edges JSON+CSV, visualisation HTML (~20 s)
python3 prepare_neo4j_import.py                                # writes neo4j_import/*.csv
# optional layers
curl -o swissprot_go_evidence.json.gz "https://rest.uniprot.org/uniprotkb/stream?query=reviewed:true&fields=accession,go&format=json&compressed=true"
python3 add_literature.py swissprot_go_evidence.json.gz        # needs ijson; ~1 min
python3 add_go_hierarchy.py                                    # GO parent links from go-basic.obo; ~10 s
python3 add_kegg.py                                            # local use only; ~45 min of KEGG REST calls
python3 add_kofam_predictions.py                               # after KofamScan (Step 7d): ~/peptide_models/kofam_job/kofam_predicted.tsv
./setup_neo4j.sh                                               # fresh Neo4j import of all of it (~30 s)
```

`neo4j_docker/neo4j.sh rebuild` imports the base graph only, from `neo4j_docker/import/` (copy `neo4j_import/{proteins,go_terms,has_go_term}.csv` there).

These scripts use only the Python standard library. The original `pipeline/step7_build_global_knowledge_graph.py` builds the same graph as GraphML and needs `networkx`.

Alternatively, download `neo4j_import_csvs.zip` from Releases, unzip it into `neo4j_docker/import/` and run `./neo4j.sh rebuild`.

## Visualisation

`global_kg_visualization.html` is a self-contained page (it loads vis-network from a CDN). Open it in a browser to see:

- **GO overview:** the 150 most-annotated GO terms, linked by how often they're annotated on the same proteins (Jaccard overlap).
- **Protein sample:** 150 random proteins with all of their real `HAS_GO_TERM` edges.

## Example queries

`queries/explore.cypher` has more. For example, step 8 as a single query, giving consensus GO terms for a set of retrieved neighbours:

```cypher
UNWIND ['A0A009IHW8','A0A023I7E1','A0A024B7W1','A0A024SC78'] AS id
MATCH (p:Protein {uniprot_id:id})-[:HAS_GO_TERM]->(g)
RETURN g.go_id, g.name, g.namespace, count(p) AS hits
ORDER BY hits DESC LIMIT 20;
```

## Data sources

- Protein annotations: [UniProtKB/Swiss-Prot](https://www.uniprot.org/) (CC BY 4.0)
- GO term names and hierarchy: [Gene Ontology](https://geneontology.org/), `go-basic.obo` (CC BY 4.0)
- Literature links: UniProtKB GO evidence (CC BY 4.0); paper records from PubMed
- KEGG Orthology and pathways: [KEGG](https://www.kegg.jp/) REST API, free for academic use, no redistribution (Kanehisa & Goto 2000, *Nucleic Acids Res.* 28:27–30)
