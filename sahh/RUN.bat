@echo off
setlocal EnableExtensions
cd /d "%~dp0"
title Sahh 2.0.1 - Build and Run

set "EXE1=%CD%\build\windows\x64\runner\Debug\smart_language.exe"
set "EXE2=%CD%\build\windows\runner\Debug\smart_language.exe"

cls
echo ==============================================================
echo Sahh 2.0.1 - Windows Build and Run
echo ==============================================================
echo.

where flutter >nul 2>nul
if errorlevel 1 (
  echo ERROR: Flutter was not found in PATH.
  pause
  exit /b 1
)

if not exist "windows\CMakeLists.txt" (
  echo ERROR: Windows desktop files are missing.
  echo This package should already contain the Windows project.
  pause
  exit /b 1
)

echo [1/3] Resolving Flutter packages...
call flutter pub get
if errorlevel 1 goto :FAILED

echo.
echo [2/3] Building Windows debug application...
echo Build output is shown live below.
call flutter build windows --debug
if errorlevel 1 goto :FAILED

set "APP_EXE="
if exist "%EXE1%" set "APP_EXE=%EXE1%"
if not defined APP_EXE if exist "%EXE2%" set "APP_EXE=%EXE2%"
if not defined APP_EXE goto :NOEXE

echo.
echo [3/3] Starting Sahh...
start "" "%APP_EXE%"
echo.
echo Application started successfully.
echo You can close this console; the app will keep running.
pause >nul
exit /b 0

:NOEXE
echo.
echo ERROR: Build succeeded but smart_language.exe was not found.
echo Expected:
echo %EXE1%
echo or:
echo %EXE2%
pause
exit /b 1

:FAILED
echo.
echo ==============================================================
echo BUILD FAILED. Read the first ERROR line above.
echo ==============================================================
pause
exit /b 1
