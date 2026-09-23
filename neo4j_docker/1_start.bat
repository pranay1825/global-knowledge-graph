@echo off
REM Start Neo4j and open the browser
wsl --cd "%~dp0." bash ./neo4j.sh start
if errorlevel 1 goto end
wsl --cd "%~dp0." bash ./neo4j.sh open
:end
pause
