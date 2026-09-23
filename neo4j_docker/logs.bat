@echo off
REM Follow Neo4j logs (Ctrl+C to exit)
wsl --cd "%~dp0." bash ./neo4j.sh logs
pause
