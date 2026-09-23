@echo off
REM Show whether Neo4j is running and node counts
wsl --cd "%~dp0." bash ./neo4j.sh status
pause
