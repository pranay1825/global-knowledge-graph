@echo off
REM Re-import everything from import\*.csv (replaces current DB)
wsl --cd "%~dp0." bash ./neo4j.sh rebuild
pause
