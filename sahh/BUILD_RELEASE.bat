@echo off
setlocal EnableExtensions
cd /d "%~dp0"
title Sahh 2.0.1 - Release Build

echo ==============================================================
echo Sahh 2.0.1 - Release Build
echo ==============================================================
where flutter >nul 2>nul
if errorlevel 1 (
  echo ERROR: Flutter was not found in PATH.
  pause
  exit /b 1
)
call flutter pub get
if errorlevel 1 goto :FAILED
call flutter build windows --release
if errorlevel 1 goto :FAILED

echo.
echo RELEASE BUILD COMPLETED.
echo Look under build\windows\x64\runner\Release\
pause
exit /b 0

:FAILED
echo.
echo RELEASE BUILD FAILED. Read the error above.
pause
exit /b 1
