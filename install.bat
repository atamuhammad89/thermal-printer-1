@echo off
title Print Agent - Install
cd /d %~dp0

echo ===============================
echo   Print Agent - Installation
echo ===============================

where node >nul 2>nul
if %errorlevel% neq 0 (
  echo ERROR: Node.js not installed.
  echo Please install Node.js LTS first.
  pause
  exit /b 1
)

echo Node Version:
node -v

echo Installing packages...
npm install
if %errorlevel% neq 0 (
  echo ERROR: npm install failed.
  pause
  exit /b 1
)

echo.
echo ✅ Install complete!
pause
