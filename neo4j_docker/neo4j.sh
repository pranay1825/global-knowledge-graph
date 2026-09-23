#!/usr/bin/env bash
# Manage the knowledge-graph Neo4j container.
# Usage: ./neo4j.sh {start|stop|restart|status|logs|open|shell|backup|restore [file]|rebuild}
#
# Layout (this folder, on Windows):
#   import\    neo4j-admin CSVs used by "rebuild"
#   backups\   neo4j-YYYYmmdd-HHMM.dump files written by "backup"
# The live database stays in WSL at ~/neo4j_kg/data (fast Linux filesystem).
set -euo pipefail
cd "$(dirname "$0")"

NAME=neo4j-kg
IMG=neo4j:5-community
PW=kgpassword123
DATA="$HOME/neo4j_kg/data"
HERE="$PWD"

exists()  { docker container inspect "$NAME" >/dev/null 2>&1; }
running() { [ "$(docker container inspect -f '{{.State.Running}}' "$NAME" 2>/dev/null)" = "true" ]; }

need_image() {
  docker image inspect "$IMG" >/dev/null 2>&1 && return
  if [ -f "$HERE/images/neo4j5-image.tar.gz" ]; then
    echo "Loading image from images/neo4j5-image.tar.gz ..."
    docker load -i "$HERE/images/neo4j5-image.tar.gz"
  else
    docker pull "$IMG"
  fi
}

wait_ready() {
  echo -n "Waiting for Neo4j"
  for _ in $(seq 60); do
    docker exec "$NAME" cypher-shell -u neo4j -p "$PW" "RETURN 1" >/dev/null 2>&1 && { echo " ready."; return; }
    echo -n "."; sleep 2
  done
  echo; echo "Neo4j did not become ready - check: ./neo4j.sh logs"; exit 1
}

create() {
  need_image
  mkdir -p "$DATA"
  docker run -d --name "$NAME" --restart unless-stopped \
    -p 7474:7474 -p 7687:7687 -v "$DATA":/data \
    -e NEO4J_AUTH=neo4j/$PW \
    -e NEO4J_server_memory_heap_max__size=2G \
    -e NEO4J_server_memory_pagecache_size=1G \
    "$IMG" >/dev/null
}

start() {
  if running; then echo "Already running."
  elif exists; then docker start "$NAME" >/dev/null
  else create
  fi
  wait_ready
  echo "Browser: http://localhost:7474   bolt: neo4j://localhost:7687   user neo4j / $PW"
}

stop_db() { if running; then docker stop "$NAME" >/dev/null; echo "Stopped."; fi; }

offline() {  # run neo4j-admin against the data dir while the server is stopped
  need_image
  docker run --rm -v "$DATA":/data -v "$HERE/backups":/backups -v "$HERE/import":/import "$IMG" "$@"
}

case "${1:-status}" in
  start)   start ;;
  stop)    stop_db ;;
  restart) stop_db; start ;;
  status)
    if running; then
      echo "RUNNING  http://localhost:7474"
      docker exec "$NAME" cypher-shell -u neo4j -p "$PW" --format plain \
        "MATCH (n) RETURN labels(n)[0] AS label, count(*) AS count" 2>/dev/null || true
    elif exists; then echo "STOPPED  (run start)"
    else echo "NOT CREATED  (run start, or rebuild to import from import/)"
    fi ;;
  logs)    docker logs --tail 100 -f "$NAME" ;;
  open)    cmd.exe /c start "" http://localhost:7474 2>/dev/null || echo "Open http://localhost:7474" ;;
  shell)   docker exec -it "$NAME" cypher-shell -u neo4j -p "$PW" ;;
  backup)
    was_running=false; running && was_running=true
    stop_db
    offline neo4j-admin database dump neo4j --to-path=/backups --overwrite-destination
    f="backups/neo4j-$(date +%Y%m%d-%H%M).dump"
    mv backups/neo4j.dump "$f"
    echo "Backup written: $f ($(du -h "$f" | cut -f1))"
    $was_running && start || true ;;
  restore)
    f="${2:-$(ls -t backups/*.dump 2>/dev/null | head -1)}"
    [ -n "$f" ] && [ -f "$f" ] || { echo "No .dump file found in backups/"; exit 1; }
    echo "Restoring $f (replaces the current database)"
    stop_db
    tmp=$(mktemp -d); cp "$f" "$tmp/neo4j.dump"
    docker run --rm -v "$DATA":/data -v "$tmp":/restore "$IMG" \
      neo4j-admin database load neo4j --from-path=/restore --overwrite-destination
    rm -rf "$tmp"
    start ;;
  rebuild)
    echo "Rebuilding database from import/*.csv (replaces the current database)"
    stop_db
    offline neo4j-admin database import full neo4j --overwrite-destination \
      --nodes=/import/proteins.csv --nodes=/import/go_terms.csv \
      --relationships=/import/has_go_term.csv
    start
    docker exec "$NAME" cypher-shell -u neo4j -p "$PW" \
      "CREATE INDEX protein_id IF NOT EXISTS FOR (p:Protein) ON (p.uniprot_id);
       CREATE INDEX go_id IF NOT EXISTS FOR (g:GOTerm) ON (g.go_id);
       CREATE INDEX go_name IF NOT EXISTS FOR (g:GOTerm) ON (g.name);" ;;
  *) echo "Usage: $0 {start|stop|restart|status|logs|open|shell|backup|restore [file]|rebuild}"; exit 1 ;;
esac
