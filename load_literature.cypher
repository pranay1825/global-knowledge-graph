// Add the literature (add_literature.py output) to a running Neo4j graph without re-importing it.
// Copy papers.csv and supports.csv into the server's import folder first:
//   docker cp neo4j_import/papers.csv neo4j-kg:/var/lib/neo4j/import/
//   docker cp neo4j_import/supports.csv neo4j-kg:/var/lib/neo4j/import/
//   docker exec -i neo4j-kg cypher-shell -u neo4j -p kgpassword123 < load_literature.cypher
// (setup_neo4j.sh does the same during a full import.)

CREATE CONSTRAINT paper_id IF NOT EXISTS FOR (p:Paper) REQUIRE p.pmid IS UNIQUE;
CREATE INDEX supports_protein IF NOT EXISTS FOR ()-[s:SUPPORTS]-() ON (s.uniprot_id);

LOAD CSV WITH HEADERS FROM 'file:///papers.csv' AS row
CALL (row) { MERGE (:Paper {pmid: row.`pmid:ID`}) } IN TRANSACTIONS OF 20000 ROWS;

LOAD CSV WITH HEADERS FROM 'file:///supports.csv' AS row
CALL (row) {
  MATCH (pa:Paper {pmid: row.`:START_ID`})
  MATCH (g:GOTerm {go_id: row.`:END_ID`})
  MERGE (pa)-[s:SUPPORTS {uniprot_id: row.uniprot_id}]->(g)
  SET s.evidence = row.evidence
} IN TRANSACTIONS OF 20000 ROWS;

MATCH (p:Paper) WITH count(p) AS papers
MATCH ()-[s:SUPPORTS]->() RETURN papers, count(s) AS supports;
