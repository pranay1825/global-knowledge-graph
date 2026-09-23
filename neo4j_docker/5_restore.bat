@echo off
REM Restore the newest .dump in backups\ (replaces current DB)
wsl --cd "%~dp0." bash ./neo4j.sh restore
pause
