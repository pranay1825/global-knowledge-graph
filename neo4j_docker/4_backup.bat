@echo off
REM Write a .dump backup into backups\
wsl --cd "%~dp0." bash ./neo4j.sh backup
pause
