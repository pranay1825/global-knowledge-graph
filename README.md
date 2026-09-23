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

## Repository layout

```
pipeline/       step7 builds the graph with NetworkX (GraphML), step8 queries it for FAISS hits
kg_build/       graph export without NetworkX + interactive browser visualisation
neo4j_docker/   run the graph in Neo4j via Docker (Windows .bat launchers + neo4j.sh)
queries/        exploration Cypher queries
```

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
cd kg_build
curl -LO https://purl.obolibrary.org/obo/go/go-basic.obo      # GO term names
python3 export_global_kg.py ../../swissprot_full.tsv           # nodes/edges JSON+CSV, visualisation HTML (~20 s)
python3 prepare_neo4j_import.py                                # writes ../neo4j_docker/import/*.csv
cd ../neo4j_docker && ./neo4j.sh rebuild                        # bulk import (~15 s)
```

These scripts use only the Python standard library. The original `pipeline/step7_build_global_knowledge_graph.py` builds the same graph as GraphML and needs `networkx`.

Alternatively, download `neo4j_import_csvs.zip` from Releases, unzip it into `neo4j_docker/import/` and run `./neo4j.sh rebuild`.

## Visualisation

`kg_build/global_kg_visualization.html` is a self-contained page (it loads vis-network from a CDN). Open it in a browser to see:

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
- GO term names: [Gene Ontology](https://geneontology.org/), `go-basic.obo` (CC BY 4.0)
