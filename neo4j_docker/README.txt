NEO4J KNOWLEDGE GRAPH - DOCKER FOLDER
=====================================
Swiss-Prot global knowledge graph: 575,503 Protein + 28,507 GOTerm nodes,
3,372,648 HAS_GO_TERM relationships.

Browser : http://localhost:7474
Bolt    : neo4j://localhost:7687
Login   : neo4j / kgpassword123

DOUBLE-CLICK
  1_start.bat       start Neo4j (creates the container if needed) and open the browser
  2_stop.bat        stop Neo4j
  3_status.bat      running? + node counts
  4_backup.bat      write backups\neo4j-YYYYMMDD-HHMM.dump  (Neo4j is offline ~1 min)
  5_restore.bat     load the newest .dump from backups\  (REPLACES the current DB)
  6_rebuild.bat     re-import from import\*.csv            (REPLACES the current DB)
  logs.bat          follow the server log (Ctrl+C to stop)
  cypher_shell.bat  query from the terminal (:exit to leave)

FOLDERS
  import\   neo4j-admin CSVs: proteins.csv, go_terms.csv, has_go_term.csv
  backups\  .dump files - portable, load into any Neo4j 5 (Docker, Desktop, AuraDB)
  images\   neo4j5-image.tar.gz - offline copy of the Docker image; used
            automatically if the image is missing (Docker Hub is unreachable from WSL here)

WHERE THE DATABASE LIVES
  Live data is in WSL at ~/neo4j_kg/data (Linux filesystem = much faster than C:).
  Use 4_backup.bat to get a copy onto Windows.

FROM A WSL TERMINAL
  cd /mnt/c/Users/prana/Documents/LLM/neo4j_docker
  ./neo4j.sh {start|stop|restart|status|logs|open|shell|backup|restore [file]|rebuild}

ON ANOTHER MACHINE (with Docker in WSL or Linux)
  Copy this whole folder, then run 1_start.bat (or ./neo4j.sh start) followed by
  ./neo4j.sh restore  - it loads the image from images\ and the newest dump from backups\.
