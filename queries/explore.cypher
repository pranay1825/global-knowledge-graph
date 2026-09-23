// Exploration queries for the global Swiss-Prot knowledge graph
// (:Protein {uniprot_id, sequence_length, go_count})-[:HAS_GO_TERM]->(:GOTerm {go_id, name, namespace, protein_count})
// Queries returning nodes are drawn as a graph in Neo4j Browser - keep a LIMIT on those.

// ---------- Overview ----------
// GO terms / annotations per namespace (BP, MF, CC)
MATCH (g:GOTerm)
RETURN g.namespace AS ns, count(*) AS terms, sum(g.protein_count) AS annotations
ORDER BY terms DESC;

// GO annotations per protein
MATCH (p:Protein)
RETURN avg(p.go_count) AS avg_go, max(p.go_count) AS max_go,
       sum(CASE WHEN p.go_count = 0 THEN 1 ELSE 0 END) AS no_go;

// Most common GO terms
MATCH (g:GOTerm) RETURN g.go_id, g.name, g.namespace, g.protein_count
ORDER BY g.protein_count DESC LIMIT 20;

// ---------- Visual neighbourhoods ----------
// A protein and its GO terms
MATCH (p:Protein {uniprot_id:'A0A009IHW8'})-[r:HAS_GO_TERM]->(g)
RETURN p, r, g;

// Two hops: protein -> GO terms -> up to 5 other proteins per term
MATCH (p:Protein {uniprot_id:'A0A009IHW8'})-[r1:HAS_GO_TERM]->(g)
CALL (g) {
  MATCH (g)<-[r2:HAS_GO_TERM]-(other:Protein) RETURN other, r2 LIMIT 5
}
RETURN p, r1, g, other, r2;

// Proteins carrying a given term
MATCH (p:Protein)-[r:HAS_GO_TERM]->(g:GOTerm {go_id:'GO:0061844'})
RETURN p, r, g LIMIT 75;

// ---------- Function search ----------
// GO terms by keyword
MATCH (g:GOTerm) WHERE toLower(g.name) CONTAINS 'antimicrobial'
RETURN g.go_id, g.name, g.protein_count ORDER BY g.protein_count DESC;

// Terms that co-occur with a given term
MATCH (g1:GOTerm {go_id:'GO:0050829'})<-[:HAS_GO_TERM]-(p)-[:HAS_GO_TERM]->(g2:GOTerm)
WHERE g2 <> g1
RETURN g2.go_id, g2.name, count(p) AS co_occurrence
ORDER BY co_occurrence DESC LIMIT 15;

// ---------- Peptides ----------
// Functions of short peptides (<= 50 aa)
MATCH (p:Protein) WHERE p.sequence_length <= 50 AND p.go_count > 0
MATCH (p)-[:HAS_GO_TERM]->(g)
RETURN g.name, g.namespace, count(p) AS peptides
ORDER BY peptides DESC LIMIT 20;

// Short toxin peptides
MATCH (p:Protein)-[:HAS_GO_TERM]->(g:GOTerm {name:'toxin activity'})
WHERE p.sequence_length <= 50
RETURN p.uniprot_id, p.sequence_length ORDER BY p.sequence_length LIMIT 25;

// ---------- Similarity / retrieval ----------
// Most similar proteins by shared GO terms (Jaccard)
MATCH (a:Protein {uniprot_id:'A0A009IHW8'})-[:HAS_GO_TERM]->(g)<-[:HAS_GO_TERM]-(b:Protein)
WITH a, b, count(g) AS shared
RETURN b.uniprot_id, shared,
       round(1.0 * shared / (a.go_count + b.go_count - shared), 3) AS jaccard
ORDER BY jaccard DESC LIMIT 10;

// Step 8 in one query: consensus GO terms for FAISS-retrieved neighbours
UNWIND ['A0A009IHW8','A0A023I7E1','A0A024B7W1','A0A024SC78'] AS id
MATCH (p:Protein {uniprot_id:id})-[:HAS_GO_TERM]->(g)
RETURN g.go_id, g.name, g.namespace, count(p) AS hits
ORDER BY hits DESC LIMIT 20;

// Shortest functional path between two proteins
MATCH path = shortestPath(
  (a:Protein {uniprot_id:'A0A009IHW8'})-[:HAS_GO_TERM*..6]-(b:Protein {uniprot_id:'A0A024SC78'}))
RETURN path;
