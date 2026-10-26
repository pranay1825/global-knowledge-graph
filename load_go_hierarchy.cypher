// Add the GO hierarchy (add_go_hierarchy.py output) to a running Neo4j graph without re-importing it.
// Copy the three CSVs into the server's import folder first:
//   docker cp neo4j_import/go_ancestor_terms.csv neo4j-kg:/var/lib/neo4j/import/
//   docker cp neo4j_import/go_parents.csv neo4j-kg:/var/lib/neo4j/import/
//   docker cp neo4j_import/go_term_stats.csv neo4j-kg:/var/lib/neo4j/import/
//   docker exec -i neo4j-kg cypher-shell -u neo4j -p <password> < load_go_hierarchy.cypher
// (setup_neo4j.sh does the same during a full import when go_parents.csv exists.)

CREATE INDEX go_id IF NOT EXISTS FOR (g:GOTerm) ON (g.go_id);

// ancestors that no protein is annotated with directly
LOAD CSV WITH HEADERS FROM 'file:///go_ancestor_terms.csv' AS row
CALL (row) {
  MERGE (g:GOTerm {go_id: row.`go_id:ID`})
  ON CREATE SET g.name = row.name, g.namespace = row.namespace, g.protein_count = 0
} IN TRANSACTIONS OF 20000 ROWS;

// child -> parent links (and obsolete term -> its replacement)
LOAD CSV WITH HEADERS FROM 'file:///go_parents.csv' AS row
WITH row WHERE row.`:TYPE` = 'IS_A'
CALL (row) {
  MATCH (c:GOTerm {go_id: row.`:START_ID`})
  MATCH (p:GOTerm {go_id: row.`:END_ID`})
  MERGE (c)-[:IS_A]->(p)
} IN TRANSACTIONS OF 20000 ROWS;

LOAD CSV WITH HEADERS FROM 'file:///go_parents.csv' AS row
WITH row WHERE row.`:TYPE` = 'PART_OF'
CALL (row) {
  MATCH (c:GOTerm {go_id: row.`:START_ID`})
  MATCH (p:GOTerm {go_id: row.`:END_ID`})
  MERGE (c)-[:PART_OF]->(p)
} IN TRANSACTIONS OF 20000 ROWS;

LOAD CSV WITH HEADERS FROM 'file:///go_parents.csv' AS row
WITH row WHERE row.`:TYPE` = 'REPLACED_BY'
CALL (row) {
  MATCH (c:GOTerm {go_id: row.`:START_ID`})
  MATCH (p:GOTerm {go_id: row.`:END_ID`})
  MERGE (c)-[:REPLACED_BY]->(p)
} IN TRANSACTIONS OF 20000 ROWS;

// proteins annotated with each term or a more specific one; terms obsolete in this GO release; definitions
LOAD CSV WITH HEADERS FROM 'file:///go_term_stats.csv' AS row
CALL (row) {
  MATCH (g:GOTerm {go_id: row.go_id})
  SET g.propagated_count = toInteger(row.propagated_count), g.obsolete = row.obsolete = 'true',
      g.definition = row.definition
} IN TRANSACTIONS OF 20000 ROWS;

CALL () { MATCH (g:GOTerm) RETURN count(g) AS go_terms }
CALL () { MATCH (g:GOTerm) WHERE g.protein_count = 0 RETURN count(g) AS ancestor_only }
CALL () { MATCH ()-[r:IS_A]->() RETURN count(r) AS is_a }
CALL () { MATCH ()-[r:PART_OF]->() RETURN count(r) AS part_of }
CALL () { MATCH ()-[r:REPLACED_BY]->() RETURN count(r) AS replaced_by }
RETURN go_terms, ancestor_only, is_a, part_of, replaced_by;
