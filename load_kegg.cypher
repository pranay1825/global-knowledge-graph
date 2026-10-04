// Add KEGG (add_kegg.py output) to a running Neo4j graph without re-importing it. LOCAL USE ONLY:
// KEGG data may not be redistributed, so this stays in the local neo4j-kg database.
// Copy the CSVs into the server's import folder first:
//   docker cp kegg_import/. neo4j-kg:/var/lib/neo4j/import/
//   docker exec -i neo4j-kg cypher-shell -u neo4j -p kgpassword123 < load_kegg.cypher
// (setup_neo4j.sh does the same during a full import when kegg_import/ exists.)

CREATE CONSTRAINT ko_id IF NOT EXISTS FOR (k:KO) REQUIRE k.ko_id IS UNIQUE;
CREATE CONSTRAINT map_id IF NOT EXISTS FOR (m:Pathway) REQUIRE m.map_id IS UNIQUE;
CREATE INDEX pathway_name IF NOT EXISTS FOR (m:Pathway) ON (m.name);

LOAD CSV WITH HEADERS FROM 'file:///kos.csv' AS row
CALL (row) {
  MERGE (k:KO {ko_id: row.`ko_id:ID`})
  SET k.name = row.name, k.protein_count = toInteger(row.`protein_count:int`)
} IN TRANSACTIONS OF 20000 ROWS;

LOAD CSV WITH HEADERS FROM 'file:///pathways.csv' AS row
CALL (row) {
  MERGE (m:Pathway {map_id: row.`map_id:ID`})
  SET m.name = row.name, m.category = row.category, m.subcategory = row.subcategory,
      m.protein_count = toInteger(row.`protein_count:int`)
} IN TRANSACTIONS OF 20000 ROWS;

LOAD CSV WITH HEADERS FROM 'file:///in_ortholog.csv' AS row
CALL (row) {
  MATCH (p:Protein {uniprot_id: row.`:START_ID`})
  MATCH (k:KO {ko_id: row.`:END_ID`})
  MERGE (p)-[:IN_ORTHOLOG]->(k)
} IN TRANSACTIONS OF 20000 ROWS;

LOAD CSV WITH HEADERS FROM 'file:///in_pathway.csv' AS row
CALL (row) {
  MATCH (k:KO {ko_id: row.`:START_ID`})
  MATCH (m:Pathway {map_id: row.`:END_ID`})
  MERGE (k)-[:IN_PATHWAY]->(m)
} IN TRANSACTIONS OF 20000 ROWS;

LOAD CSV WITH HEADERS FROM 'file:///associated_with.csv' AS row
CALL (row) {
  MATCH (m:Pathway {map_id: row.`:START_ID`})
  MATCH (g:GOTerm {go_id: row.`:END_ID`})
  MERGE (m)-[a:ASSOCIATED_WITH]->(g)
  SET a.shared = toInteger(row.`shared:int`), a.jaccard = toFloat(row.`jaccard:float`)
} IN TRANSACTIONS OF 20000 ROWS;

CALL () { MATCH (k:KO) RETURN count(k) AS kos }
CALL () { MATCH (m:Pathway) RETURN count(m) AS pathways }
CALL () { MATCH ()-[r:IN_ORTHOLOG]->() RETURN count(r) AS in_ortholog }
CALL () { MATCH ()-[r:IN_PATHWAY]->() RETURN count(r) AS in_pathway }
CALL () { MATCH ()-[r:ASSOCIATED_WITH]->() RETURN count(r) AS associated_with }
RETURN kos, pathways, in_ortholog, in_pathway, associated_with;
