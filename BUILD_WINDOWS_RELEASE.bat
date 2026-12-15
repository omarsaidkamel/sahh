@echo off
setlocal EnableExtensions
cd /d "%~dp0"
title Sahh 2.0.1 - Windows Release Build
set "REALPROJECT=%~dp0sahh"
set "MAPDRIVE="
for %%D in (S R Q P O N M L K J) do (
  if not defined MAPDRIVE (
    if not exist %%D:\ set "MAPDRIVE=%%D:"
  )
)
if not defined MAPDRIVE (
  echo ERROR: No free drive letter. Move the project to C:\Sahh.
  pause
  exit /b 1
)
where flutter >nul 2>nul
if errorlevel 1 (
  echo ERROR: Flutter was not found in PATH.
  pause
  exit /b 1
)
subst %MAPDRIVE% "%REALPROJECT%"
if errorlevel 1 (
  echo ERROR: Could not create short-path drive.
  pause
  exit /b 1
)
pushd %MAPDRIVE%\
if exist build rmdir /s /q build
if exist .dart_tool rmdir /s /q .dart_tool
if exist windows\flutter\ephemeral rmdir /s /q windows\flutter\ephemeral
call flutter pub get
if errorlevel 1 goto :FAIL
call flutter build windows --release
if errorlevel 1 goto :FAIL
popd
subst %MAPDRIVE% /D >nul 2>nul
echo.
echo Release build completed successfully.
echo Output: %REALPROJECT%\build\windows\x64\runner\Release
pause
exit /b 0
:FAIL
set "RC=%ERRORLEVEL%"
popd
subst %MAPDRIVE% /D >nul 2>nul
echo.
echo BUILD FAILED.
pause
exit /b %RC%
