@echo off
setlocal EnableExtensions
cd /d "%~dp0"
title Sahh 2.0.1 - Windows Short Path Build

set "REALPROJECT=%~dp0sahh"
set "MAPDRIVE="
for %%D in (S R Q P O N M L K J) do (
  if not defined MAPDRIVE (
    if not exist %%D:\ set "MAPDRIVE=%%D:"
  )
)

if not defined MAPDRIVE (
  echo ERROR: Could not find a free drive letter for a short build path.
  echo Move this folder to C:\Sahh and run again.
  pause
  exit /b 1
)

where flutter >nul 2>nul
if errorlevel 1 (
  echo ERROR: Flutter was not found in PATH.
  pause
  exit /b 1
)

echo ==============================================================
echo Sahh 2.0.1 - Windows Build with MAX_PATH protection
echo ==============================================================
echo Real project: %REALPROJECT%
echo Short build path: %MAPDRIVE%\
echo.

subst %MAPDRIVE% "%REALPROJECT%"
if errorlevel 1 (
  echo ERROR: Could not create the temporary short-path drive.
  echo Move this folder to C:\Sahh and run again.
  pause
  exit /b 1
)

pushd %MAPDRIVE%\

rem Clear caches that may still contain the previous long absolute path.
if exist build rmdir /s /q build
if exist .dart_tool rmdir /s /q .dart_tool
if exist windows\flutter\ephemeral rmdir /s /q windows\flutter\ephemeral

echo [1/2] Resolving packages...
call flutter pub get
if errorlevel 1 goto :BUILD_FAIL

echo.
echo [2/2] Building Windows debug application...
call flutter build windows --debug
if errorlevel 1 goto :BUILD_FAIL

popd
subst %MAPDRIVE% /D >nul 2>nul

set "APP_EXE=%REALPROJECT%\build\windows\x64\runner\Debug\smart_language.exe"
if not exist "%APP_EXE%" set "APP_EXE=%REALPROJECT%\build\windows\runner\Debug\smart_language.exe"
if not exist "%APP_EXE%" (
  echo.
  echo ERROR: Build completed but smart_language.exe was not found.
  pause
  exit /b 1
)

echo.
echo Build completed successfully.
echo Starting Sahh from the normal project path...
start "" "%APP_EXE%"
echo Application started.
pause
exit /b 0

:BUILD_FAIL
set "RC=%ERRORLEVEL%"
popd
subst %MAPDRIVE% /D >nul 2>nul
echo.
echo ==============================================================
echo BUILD FAILED. Read the first ERROR line above.
echo ==============================================================
pause
exit /b %RC%
