#!/usr/bin/env bash
# Bulk-import the global KG into Neo4j (Docker) and start the server.
# Browser UI: http://localhost:7474   login: neo4j / kgpassword123
set -euo pipefail
cd "$(dirname "$0")"
IMG=neo4j:5-community
PW=kgpassword123
DATA="$HOME/neo4j_kg/data"   # keep DB on the Linux filesystem (much faster than /mnt/c)
mkdir -p "$DATA"

docker rm -f neo4j-kg >/dev/null 2>&1 || true
docker image inspect $IMG >/dev/null 2>&1 || docker pull $IMG

# Literature (add_literature.py): Paper nodes and Paper-[:SUPPORTS]->GOTerm edges, when present
LIT=()
if [ -f neo4j_import/supports.csv ]; then
  LIT=(--nodes=/import/papers.csv --relationships=/import/supports.csv)
fi

# GO hierarchy (add_go_hierarchy.py): ancestor-only GOTerm nodes and IS_A / PART_OF edges, when present
GOH=()
if [ -f neo4j_import/go_parents.csv ]; then
  GOH=(--nodes=/import/go_ancestor_terms.csv --relationships=/import/go_parents.csv)
fi

# KEGG (add_kegg.py, local use only): KO and Pathway nodes, when present
KEGG=() KEGG_MOUNT=()
if [ -f kegg_import/in_ortholog.csv ]; then
  KEGG_MOUNT=(-v "$PWD/kegg_import":/kegg)
  KEGG=(--nodes=/kegg/kos.csv --nodes=/kegg/pathways.csv --relationships=/kegg/in_ortholog.csv
        --relationships=/kegg/in_pathway.csv --relationships=/kegg/associated_with.csv)
fi

echo "Importing (fresh database)..."
docker run --rm -v "$DATA":/data -v "$PWD/neo4j_import":/import "${KEGG_MOUNT[@]}" $IMG \
  neo4j-admin database import full neo4j --overwrite-destination \
  --nodes=/import/proteins.csv --nodes=/import/go_terms.csv \
  --relationships=/import/has_go_term.csv "${LIT[@]}" "${GOH[@]}" "${KEGG[@]}"

echo "Starting server..."
docker run -d --name neo4j-kg --restart unless-stopped \
  -p 7474:7474 -p 7687:7687 -v "$DATA":/data \
  -e NEO4J_AUTH=neo4j/$PW \
  -e NEO4J_server_memory_heap_max__size=2G \
  -e NEO4J_server_memory_pagecache_size=1G \
  $IMG

until docker exec neo4j-kg cypher-shell -u neo4j -p $PW "RETURN 1" >/dev/null 2>&1; do sleep 2; done
docker exec neo4j-kg cypher-shell -u neo4j -p $PW \
  "CREATE INDEX protein_id IF NOT EXISTS FOR (p:Protein) ON (p.uniprot_id);
   CREATE INDEX go_id IF NOT EXISTS FOR (g:GOTerm) ON (g.go_id);
   CREATE INDEX go_name IF NOT EXISTS FOR (g:GOTerm) ON (g.name);
   CREATE CONSTRAINT paper_id IF NOT EXISTS FOR (p:Paper) REQUIRE p.pmid IS UNIQUE;
   CREATE INDEX supports_protein IF NOT EXISTS FOR ()-[s:SUPPORTS]-() ON (s.uniprot_id);
   CREATE CONSTRAINT ko_id IF NOT EXISTS FOR (k:KO) REQUIRE k.ko_id IS UNIQUE;
   CREATE CONSTRAINT map_id IF NOT EXISTS FOR (m:Pathway) REQUIRE m.map_id IS UNIQUE;
   CREATE INDEX pathway_name IF NOT EXISTS FOR (m:Pathway) ON (m.name);"
# GO hierarchy: each term's propagated protein count, obsolete flag and definition (properties, set after import)
if [ -f neo4j_import/go_term_stats.csv ]; then
  docker cp neo4j_import/go_term_stats.csv neo4j-kg:/var/lib/neo4j/import/
  docker exec neo4j-kg cypher-shell -u neo4j -p $PW \
    "LOAD CSV WITH HEADERS FROM 'file:///go_term_stats.csv' AS row
     CALL (row) { MATCH (g:GOTerm {go_id: row.go_id})
       SET g.propagated_count = toInteger(row.propagated_count), g.obsolete = row.obsolete = 'true',
           g.definition = row.definition }
     IN TRANSACTIONS OF 20000 ROWS;"
fi
# KofamScan-predicted KOs (add_kofam_predictions.py, local use only): IN_ORTHOLOG {source: 'kofam'} edges and counts
if [ -f kegg_import/kofam_in_ortholog.csv ] && [ ${#KEGG[@]} -gt 0 ]; then
  for f in kegg_import/kofam_*.csv; do docker cp "$f" neo4j-kg:/var/lib/neo4j/import/; done
  docker exec -i neo4j-kg cypher-shell -u neo4j -p $PW < load_kofam_predictions.cypher
fi
docker exec neo4j-kg cypher-shell -u neo4j -p $PW \
  "MATCH (n) RETURN labels(n)[0] AS label, count(*) AS n;"
echo "Ready: http://localhost:7474  (user neo4j / $PW)"
