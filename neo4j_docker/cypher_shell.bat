@echo off
REM Open a Cypher shell (type :exit to leave)
wsl --cd "%~dp0." bash ./neo4j.sh shell
pause
