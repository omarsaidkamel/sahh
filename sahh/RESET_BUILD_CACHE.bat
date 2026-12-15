@echo off
setlocal
cd /d "%~dp0"
title Sahh - Reset Build Cache

echo Resetting Flutter build cache for this project only...
call flutter clean
if exist "build\windows" rmdir /s /q "build\windows"
if exist "windows\flutter\ephemeral" rmdir /s /q "windows\flutter\ephemeral"
call flutter pub get
echo.
echo Done. Run RUN.bat now.
pause
