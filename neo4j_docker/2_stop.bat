@echo off
REM Stop Neo4j
wsl --cd "%~dp0." bash ./neo4j.sh stop
pause
