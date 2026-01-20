@echo off
title Print Agent - Running
cd /d %~dp0

echo Starting Print Agent...
echo Health: http://127.0.0.1:5000/health
echo.

node server.js

pause
